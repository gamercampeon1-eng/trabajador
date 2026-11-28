import { spawn } from "node:child_process";
import fs from "node:fs/promises";
import path from "node:path";
import os from "node:os";
import crypto from "node:crypto";

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const readable = async (file) => { try { await fs.access(file); return true; } catch { return false; } };
const PORT = 11435;
const HOST = "127.0.0.1";
const BASE_URL = `http://${HOST}:${PORT}/v1`;

export class LocalModelManager {
  constructor({ rootDir, dataDir = path.join(rootDir, "data", "models"), env = process.env } = {}) {
    this.rootDir = rootDir;
    this.dataDir = dataDir;
    this.env = env;
    this.modelPath = path.join(dataDir, "Qwen3-4B-Q4_K_M.gguf");
    this.apiKey = crypto.randomBytes(32).toString("base64url");
    this.process = null;
    this.lastError = null;
    this.lastExit = null;
  }

  async binaryPath() {
    const name = process.platform === "win32" ? "llama-server.exe" : "llama-server";
    const candidates = [
      this.env.TRABAJODOR_LLAMA_SERVER,
      path.join(this.rootDir, "tools", "llama", name),
      path.join(this.rootDir, "tools", name),
    ].filter(Boolean);
    for (const candidate of candidates) if (await readable(candidate)) return candidate;
    const searchRoot = path.join(this.rootDir, "tools", "llama");
    const walk = async (dir, depth = 0) => {
      if (depth > 4) return null;
      let entries = [];
      try { entries = await fs.readdir(dir, { withFileTypes: true }); } catch { return null; }
      for (const entry of entries) {
        const candidate = path.join(dir, entry.name);
        if (entry.isFile() && entry.name === name && await readable(candidate)) return candidate;
      }
      for (const entry of entries) {
        if (entry.isDirectory()) {
          const result = await walk(path.join(dir, entry.name), depth + 1);
          if (result) return result;
        }
      }
      return null;
    };
    return walk(searchRoot);
  }

  async status() {
    const binary = await this.binaryPath();
    const model = await readable(this.modelPath);
    const running = Boolean(this.process && this.process.exitCode === null && !this.process.killed);
    const stat = model ? await fs.stat(this.modelPath).catch(() => null) : null;
    return {
      engine: "llama.cpp",
      running: Boolean(this.process && this.process.exitCode === null && !this.process.killed && await this.health()),
      available: Boolean(binary && model),
      binaryAvailable: Boolean(binary),
      modelAvailable: model,
      model: path.basename(this.modelPath),
      modelBytes: stat?.size || 0,
      port: PORT,
      host: HOST,
      context: Math.floor(os.totalmem() / 1024 ** 3) >= 16 ? 8192 : Math.floor(os.totalmem() / 1024 ** 3) >= 8 ? 6144 : 4096,
      threads: Math.max(2, Math.min(Math.floor(os.totalmem() / 1024 ** 3) < 8 ? 2 : 4, os.cpus().length - 1)),
      reason: !binary ? "Falta el motor portable llama.cpp. Ejecuta PREPARAR_EDUCAANDOS.sh."
        : !model ? "Falta el modelo Qwen3 4B en data/models. Ejecuta PREPARAR_EDUCAANDOS.sh."
        : this.lastError || (this.lastExit !== null && !running ? `La IA local se cerró con código ${this.lastExit}.` : null),
    };
  }

  async health() {
    try {
      const response = await fetch(`http://${HOST}:${PORT}/health`, { signal: AbortSignal.timeout(1000) });
      return response.ok;
    } catch { return false; }
  }

  async rotateLog(logPath) {
    try {
      const info = await fs.stat(logPath);
      if (info.size > 2 * 1024 * 1024) {
        const previous = logPath + ".1";
        await fs.rm(previous, { force: true });
        await fs.rename(logPath, previous);
      }
    } catch (error) {
      if (error.code !== "ENOENT") throw error;
    }
  }

  async start() {
    if (this.process && this.process.exitCode === null && !this.process.killed && await this.health()) {
      return { ...(await this.status()), running: true };
    }
    if (await this.health()) throw new Error("El puerto 11435 ya está ocupado por otro proceso local. Cierra ese proceso antes de iniciar la IA de Trabajodor.");
    const status = await this.status();
    if (!status.available) throw new Error(status.reason);
    if (this.process && this.process.exitCode === null) {
      const deadline = Date.now() + 12000;
      while (Date.now() < deadline) {
        if (await this.health()) return { ...(await this.status()), running: true };
        await wait(250);
      }
      throw new Error("llama.cpp no respondió en el puerto local 11435.");
    }
    const binary = await this.binaryPath();
    await fs.mkdir(this.dataDir, { recursive: true });
    const args = [
      "--model", this.modelPath,
      "--alias", "Qwen3-4B-Q4_K_M",
      "--api-key", this.apiKey,
      "--host", HOST,
      "--port", String(PORT),
      "--ctx-size", String(status.context),
      "--threads", String(status.threads),
      "--threads-batch", String(status.threads),
      "--n-gpu-layers", "0",
      "--batch-size", "256",
      "--ubatch-size", "128",
      "--parallel", "1",
      "--no-webui",
    ];
    const logPath = path.join(this.dataDir, "llama-server.log");
    await this.rotateLog(logPath);
    const log = await fs.open(logPath, "a");
    const child = spawn(binary, args, { cwd: this.dataDir, windowsHide: true, stdio: ["ignore", "pipe", "pipe"] });
    this.process = child;
    this.lastError = null;
    this.lastExit = null;
    child.stdout.on("data", (chunk) => { log.write(chunk); });
    child.stderr.on("data", (chunk) => { log.write(chunk); });
    child.once("error", (error) => {
      this.lastError = error.message;
      this.process = null;
      log.close().catch(() => {});
    });
    child.once("exit", (code) => {
      this.lastExit = code;
      this.process = null;
      log.close().catch(() => {});
    });
    const deadline = Date.now() + 180000;
    while (Date.now() < deadline) {
      if (child.exitCode !== null || !this.process) {
        const output = await fs.readFile(logPath, "utf8").catch(() => "");
        throw new Error(this.lastError || output.slice(-1800) || "llama.cpp no pudo iniciarse.");
      }
      if (await this.health()) return { ...(await this.status()), running: true };
      await wait(500);
    }
    await this.stop();
    throw new Error("La IA local tardó más de 3 minutos en iniciar. Revisa data/models/llama-server.log.");
  }

  async stop() {
    if (!this.process || this.process.exitCode !== null) return this.status();
    const child = this.process;
    child.kill("SIGTERM");
    const deadline = Date.now() + 10000;
    while (Date.now() < deadline && child.exitCode === null) await wait(250);
    if (child.exitCode === null) child.kill("SIGKILL");
    return this.status();
  }

  get baseUrl() { return BASE_URL; }
  get authorization() { return "Bearer " + this.apiKey; }
}
