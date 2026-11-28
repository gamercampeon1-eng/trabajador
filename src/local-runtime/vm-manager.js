import { spawn } from "node:child_process";
import fs from "node:fs/promises";
import path from "node:path";
import net from "node:net";
import os from "node:os";

const delay = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const exists = async (file) => { try { await fs.access(file); return true; } catch { return false; } };

function portIsOpen(port, host = "127.0.0.1") {
  return new Promise((resolve) => {
    const socket = net.createConnection({ host, port });
    socket.setTimeout(500);
    socket.once("connect", () => { socket.destroy(); resolve(true); });
    socket.once("error", () => resolve(false));
    socket.once("timeout", () => { socket.destroy(); resolve(false); });
  });
}

async function freePort(start = 5900, end = 5999) {
  for (let port = start; port <= end; port += 1) {
    if (!(await portIsOpen(port))) return port;
  }
  throw new Error("No hay ningún puerto VNC local disponible.");
}

export class VmManager {
  constructor({ rootDir, dataDir = path.join(rootDir, "data", "linux-vm"), env = process.env } = {}) {
    this.rootDir = rootDir;
    this.dataDir = dataDir;
    this.env = env;
    this.diskPath = path.join(dataDir, "debian.qcow2");
    this.isoPath = path.join(dataDir, "debian-install.iso");
    this.statePath = path.join(dataDir, "state.json");
    this.logPath = path.join(dataDir, "qemu.log");
    this.child = null;
    this.vncPort = null;
    this.lastExit = null;
    this.lastError = null;
  }

  async loadState() {
    try {
      const value = JSON.parse(await fs.readFile(this.statePath, "utf8"));
      return { installed: value.installed === true };
    } catch { return { installed: false }; }
  }

  async saveState(value) {
    await fs.mkdir(this.dataDir, { recursive: true });
    const temp = this.statePath + ".tmp";
    await fs.writeFile(temp, JSON.stringify(value, null, 2), { mode: 0o600 });
    await fs.rename(temp, this.statePath);
  }

  async resolveBinaries() {
    const win = process.platform === "win32";
    const exe = win ? "qemu-system-x86_64.exe" : "qemu-system-x86_64";
    const img = win ? "qemu-img.exe" : "qemu-img";
    const candidates = [
      this.env.TRABAJODOR_QEMU_BIN,
      path.join(this.rootDir, "tools", "qemu", exe),
      path.join(this.rootDir, "tools", exe),
      win ? "C:\\Program Files\\qemu\\qemu-system-x86_64.exe" : "/usr/bin/qemu-system-x86_64",
      win ? "C:\\Program Files\\QEMU\\qemu-system-x86_64.exe" : "/usr/local/bin/qemu-system-x86_64",
      ...String(this.env.PATH || "").split(path.delimiter).map((folder) => path.join(folder, exe)),
    ].filter(Boolean);
    let qemuPath = null;
    for (const item of candidates) {
      if (await exists(item)) { qemuPath = item; break; }
    }
    const qemuImgPath = this.env.TRABAJODOR_QEMU_IMG || (qemuPath && (path.isAbsolute(qemuPath)
      ? path.join(path.dirname(qemuPath), img) : img));
    const qemuImgAvailable = qemuImgPath ? (path.isAbsolute(qemuImgPath) ? await exists(qemuImgPath) : true) : false;
    return { qemuPath, qemuImgPath, qemuImgAvailable };
  }

  async hasKvm() {
    if (process.platform !== "linux") return false;
    try {
      const handle = await fs.open("/dev/kvm", "r+");
      await handle.close();
      return true;
    } catch { return false; }
  }

  async status() {
    const bins = await this.resolveBinaries();
    const state = await this.loadState();
    const diskExists = await exists(this.diskPath);
    const isoExists = await exists(this.isoPath);
    const running = Boolean(this.child && this.child.exitCode === null && !this.child.killed);
    const diskStat = diskExists ? await fs.stat(this.diskPath).catch(() => null) : null;
    return {
      supportedHost: ["win32", "linux", "darwin"].includes(process.platform),
      host: process.platform,
      architecture: os.arch(),
      qemuAvailable: Boolean(bins.qemuPath),
      qemuImgAvailable: bins.qemuImgAvailable,
      diskExists,
      diskBytes: diskStat?.size ?? 0,
      isoExists,
      installed: state.installed,
      running,
      vncReady: running && this.vncPort ? await portIsOpen(this.vncPort) : false,
      memoryMb: Math.min(8192, Math.max(2048, Number(this.env.TRABAJODOR_VM_RAM_MB) || Math.min(4096, Math.floor(os.totalmem() / 1024 ** 3 * 256) * 1024))),
      cpus: Math.min(6, Math.max(2, Number(this.env.TRABAJODOR_VM_CPUS) || Math.max(2, Math.min(4, os.cpus().length - 1)))),
      acceleration: this.env.TRABAJODOR_VM_ACCEL || (process.platform === "win32" ? "whpx" : process.platform === "darwin" ? "hvf" : (await this.hasKvm() ? "kvm" : "tcg")),
      reason: !bins.qemuPath ? "No encuentro QEMU. Ejecuta PREPARAR_EDUCAANDOS.sh para preparar el motor portable."
        : !bins.qemuImgAvailable ? "No encuentro qemu-img junto a QEMU."
        : !isoExists && !state.installed ? "Falta el DVD de instalación de Debian. Ejecuta PREPARAR_EDUCAANDOS.sh desde el USB."
        : this.lastError || (this.lastExit !== null && !running ? `QEMU se cerró con código ${this.lastExit}.` : null),
    };
  }

  async prepareDisk() {
    const bins = await this.resolveBinaries();
    if (!bins.qemuPath || !bins.qemuImgAvailable) throw new Error("QEMU y qemu-img deben estar disponibles. Consulta la guía de preparación.");
    await fs.mkdir(this.dataDir, { recursive: true });
    if (!(await exists(this.diskPath))) {
      await new Promise((resolve, reject) => {
        const proc = spawn(bins.qemuImgPath, ["create", "-f", "qcow2", this.diskPath, "32G"], { windowsHide: true });
        let error = "";
        proc.stderr?.on("data", (chunk) => { error += chunk.toString(); });
        proc.once("error", reject);
        proc.once("exit", (code) => code === 0 ? resolve() : reject(new Error(error || `qemu-img terminó con código ${code}`)));
      });
    }
    return this.status();
  }

  async markInstalled() {
    if (!(await exists(this.diskPath))) throw new Error("Primero prepara el disco virtual.");
    await this.saveState({ installed: true, installedAt: new Date().toISOString() });
    return this.status();
  }

  async rotateLog() {
    try {
      const info = await fs.stat(this.logPath);
      if (info.size > 2 * 1024 * 1024) {
        const previous = this.logPath + ".1";
        await fs.rm(previous, { force: true });
        await fs.rename(this.logPath, previous);
      }
    } catch (error) {
      if (error.code !== "ENOENT") throw error;
    }
  }

  async start() {
    const current = await this.status();
    if (current.running) return current;
    const bins = await this.resolveBinaries();
    if (!bins.qemuPath || !bins.qemuImgAvailable) throw new Error("QEMU no está preparado. Consulta la guía de preparación.");
    const state = await this.loadState();
    if (!(await exists(this.diskPath))) await this.prepareDisk();
    if (!state.installed && !(await exists(this.isoPath))) throw new Error("Falta el DVD de instalación de Debian. Ejecuta PREPARAR_EDUCAANDOS.sh.");
    const port = await freePort();
    const display = port - 5900;
    const accel = this.env.TRABAJODOR_VM_ACCEL || (process.platform === "win32" ? "whpx" : process.platform === "darwin" ? "hvf" : (await this.hasKvm() ? "kvm" : "tcg"));
    const memoryMb = Math.min(8192, Math.max(2048, Number(this.env.TRABAJODOR_VM_RAM_MB) || Math.min(4096, Math.floor(os.totalmem() / 1024 ** 3 * 256) * 1024)));
    const cpus = Math.min(6, Math.max(2, Number(this.env.TRABAJODOR_VM_CPUS) || Math.max(2, Math.min(4, os.cpus().length - 1))));
    const args = [
      "-name", "Trabajodor-Linux",
      "-machine", "q35",
      "-accel", accel,
      "-cpu", accel === "kvm" ? "host" : "max",
      "-smp", String(cpus),
      "-m", String(memoryMb),
      "-drive", `file=${this.diskPath},if=virtio,format=qcow2`,
      "-device", "virtio-vga",
      "-device", "qemu-xhci",
      "-device", "usb-tablet",
      "-display", "none",
      "-vnc", `127.0.0.1:${display}`,
      "-monitor", "stdio",
    ];
    if (this.env.TRABAJODOR_VM_NETWORK === "nat") {
      args.push("-netdev", "user,id=net0", "-device", "virtio-net-pci,netdev=net0");
    } else {
      args.push("-nic", "none");
    }
    if (!state.installed) args.push("-cdrom", this.isoPath, "-boot", "once=d,menu=off");
    await fs.mkdir(this.dataDir, { recursive: true });
    await this.rotateLog();
    const log = await fs.open(this.logPath, "a");
    const child = spawn(bins.qemuPath, args, { cwd: this.dataDir, windowsHide: true, stdio: ["pipe", "ignore", "pipe"] });
    this.child = child;
    this.vncPort = port;
    this.lastError = null;
    this.lastExit = null;
    child.stderr.on("data", (chunk) => { log.write(chunk); });
    child.once("error", (error) => { this.lastError = error.message; this.child = null; this.vncPort = null; log.close().catch(() => {}); });
    child.once("exit", (code) => {
      this.lastExit = code;
      this.child = null;
      this.vncPort = null;
      log.close().catch(() => {});
    });
    await delay(500);
    if (child.exitCode !== null || !this.child) {
      const detail = await fs.readFile(this.logPath, "utf8").catch(() => "");
      throw new Error(this.lastError || detail.slice(-1500) || "QEMU no pudo iniciar.");
    }
    const deadline = Date.now() + 12000;
    while (Date.now() < deadline) {
      if (child.exitCode !== null) break;
      if (await portIsOpen(port)) return this.status();
      await delay(250);
    }
    if (child.exitCode !== null) {
      const detail = await fs.readFile(this.logPath, "utf8").catch(() => "");
      throw new Error(detail.slice(-1500) || "QEMU se cerró al iniciar.");
    }
    await this.forceStop();
    throw new Error("QEMU arrancó, pero el escritorio VNC no respondió. Se ha detenido para evitar dejar la VM ejecutándose en segundo plano. Revisa data/linux-vm/qemu.log.");
  }

  async stop() {
    if (!this.child || this.child.exitCode !== null) return this.status();
    const child = this.child;
    try { child.stdin.write("system_powerdown\n"); } catch { /* el invitado puede estar cerrándose */ }
    const deadline = Date.now() + 20000;
    while (Date.now() < deadline && child.exitCode === null) await delay(250);
    if (child.exitCode === null) return { ...(await this.status()), stopping: true, reason: "Se solicitó el apagado al Linux. Si no responde, apágalo desde el propio escritorio." };
    return this.status();
  }

  async forceStop() {
    const child = this.child;
    if (!child || child.exitCode !== null) return this.status();
    child.kill("SIGTERM");
    const deadline = Date.now() + 5000;
    while (Date.now() < deadline && child.exitCode === null) await delay(200);
    if (child.exitCode === null) child.kill("SIGKILL");
    const finalDeadline = Date.now() + 3000;
    while (Date.now() < finalDeadline && child.exitCode === null) await delay(100);
    return this.status();
  }

  getVncPort() {
    if (!this.child || this.child.exitCode !== null || !this.vncPort) return null;
    return this.vncPort;
  }
}
