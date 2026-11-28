import http from "node:http";
import fs from "node:fs/promises";
import path from "node:path";
import crypto from "node:crypto";
import net from "node:net";
import { fileURLToPath } from "node:url";
import { WebSocketServer } from "ws";
import { VmManager } from "./vm-manager.js";
import { MoodleConnector, generateAssignmentDraft, chatWithLocalModel } from "./moodle-agent.js";
import { LocalModelManager } from "./llm-manager.js";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");
const HOST = "127.0.0.1";
const PORT = 4179;
const DATA_DIR = path.resolve(process.env.TRABAJODOR_DATA_DIR || path.join(ROOT, "data"));
const ORIGIN = `http://${HOST}:${PORT}`;
const BODY_LIMIT = 512 * 1024;
const SESSION = crypto.randomBytes(32).toString("base64url");
const MIME = {
  ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8", ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml", ".png": "image/png", ".ico": "image/x-icon", ".md": "text/markdown; charset=utf-8",
  ".woff": "font/woff", ".woff2": "font/woff2",
};
const vm = new VmManager({ rootDir: ROOT, dataDir: path.join(DATA_DIR, "linux-vm") });
const moodle = new MoodleConnector();
const modelManager = new LocalModelManager({ rootDir: ROOT, dataDir: path.join(DATA_DIR, "models") });
const draftsDir = path.join(DATA_DIR, "moodle-drafts");
const tasksFile = path.join(DATA_DIR, "tasks.json");
const tickets = new Map();
const wss = new WebSocketServer({ noServer: true, maxPayload: 8 * 1024 * 1024, perMessageDeflate: false });

function isLoopback(address = "") {
  return address === "127.0.0.1" || address === "::1" || address === "::ffff:127.0.0.1";
}
function send(res, status, value, headers = {}) {
  const body = Buffer.from(typeof value === "string" ? value : JSON.stringify(value));
  res.writeHead(status, {
    "Content-Type": typeof value === "string" ? "text/plain; charset=utf-8" : "application/json; charset=utf-8",
    "Content-Length": body.length,
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Content-Security-Policy": `default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; connect-src 'self' ws://${HOST}:${PORT}; frame-ancestors 'none'; base-uri 'none'; form-action 'self'`,
    ...headers,
  });
  res.end(body);
}
function reject(res, status, message) {
  return send(res, status, { error: { message } });
}
function checkLocal(req) {
  return isLoopback(req.socket.remoteAddress)
    && req.headers.host === `${HOST}:${PORT}`;
}
function hasLocalSession(req) {
  return String(req.headers.cookie || "").split(";").some((part) => part.trim() === `trabajodor_local=${SESSION}`);
}
function checkAction(req) {
  return checkLocal(req) && req.headers.origin === ORIGIN && hasLocalSession(req);
}
async function readJson(req) {
  const type = String(req.headers["content-type"] || "").toLowerCase();
  if (!type.startsWith("application/json")) throw Object.assign(new Error("Se esperaba JSON."), { status: 415 });
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > BODY_LIMIT) throw Object.assign(new Error("La petición es demasiado grande."), { status: 413 });
    chunks.push(chunk);
  }
  try { return JSON.parse(Buffer.concat(chunks).toString("utf8") || "{}"); }
  catch { throw Object.assign(new Error("JSON no válido."), { status: 400 }); }
}
async function staticFile(req, res, pathname) {
  let decoded;
  try { decoded = decodeURIComponent(pathname); } catch { return reject(res, 400, "Ruta no válida."); }
  let base = ROOT;
  let relative = decoded === "/" ? "index.html" : decoded.replace(/^\/+/, "");
  const isNoVnc = relative.startsWith("vendor/novnc/");
  if (isNoVnc) {
    base = path.join(ROOT, "node_modules", "@novnc", "novnc");
    relative = relative.slice("vendor/novnc/".length);
  } else {
    const publicRootFile = new Set(["index.html", "app.js", "styles.css"]);
    const publicDoc = relative.startsWith("docs/") && relative.endsWith(".md")
      && !relative.split("/").some((part) => part === "." || part === "..");
    if (!publicRootFile.has(relative) && !publicDoc) return reject(res, 404, "No encontrado.");
  }
  const file = path.resolve(base, relative);
  if (!file.startsWith(base + path.sep) || !MIME[path.extname(file)]) return reject(res, 404, "No encontrado.");
  try {
    const data = await fs.readFile(file);
    const headers = {
      "Content-Type": MIME[path.extname(file)],
      "Content-Length": data.length,
      "Cache-Control": file.includes("node_modules") ? "public, max-age=86400" : "no-cache",
      "X-Content-Type-Options": "nosniff",
    };
    if (decoded === "/" || decoded === "/index.html") {
      headers["Set-Cookie"] = `trabajodor_local=${SESSION}; HttpOnly; SameSite=Strict; Path=/; Max-Age=43200`;
      headers["Content-Security-Policy"] = `default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; connect-src 'self' ws://${HOST}:${PORT}; frame-ancestors 'none'; base-uri 'none'; form-action 'self'`;
    }
    res.writeHead(200, headers);
    res.end(req.method === "HEAD" ? undefined : data);
  } catch { reject(res, 404, "No encontrado."); }
}

const server = http.createServer(async (req, res) => {
  if (!checkLocal(req)) return reject(res, 403, "Trabajodor solo acepta conexiones desde este PC en 127.0.0.1.");
  let url;
  try { url = new URL(req.url, ORIGIN); } catch { return reject(res, 400, "URL no válida."); }
  try {
    if (url.pathname === "/api/health" && req.method === "GET") return send(res, 200, { ok: true, localOnly: true });

    if (url.pathname.startsWith("/api/") && !hasLocalSession(req)) {
      return reject(res, 403, "Abre Trabajodor desde la dirección local para acceder a los datos de esta sesión.");
    }

    if (url.pathname === "/api/vm/status" && req.method === "GET") return send(res, 200, await vm.status());
    if (url.pathname === "/api/llm/status" && req.method === "GET") return send(res, 200, await modelManager.status());

    if (url.pathname === "/api/tasks" && req.method === "GET") {
      let tasks = [];
      try {
        const stored = JSON.parse(await fs.readFile(tasksFile, "utf8"));
        if (!Array.isArray(stored)) throw new Error("El archivo de tareas de la USB está dañado.");
        tasks = stored
          .filter((task) => task && typeof task.title === "string" && typeof task.done === "boolean")
          .slice(0, 500)
          .map((task) => ({ title: task.title.trim().slice(0, 120), done: task.done }))
          .filter((task) => task.title.length > 0);
      } catch (error) {
        if (error.code !== "ENOENT") throw error;
      }
      return send(res, 200, { tasks, storage: "usb" });
    }
    if (url.pathname === "/api/tasks" && req.method === "PUT") {
      const body = await readJson(req);
      if (!Array.isArray(body.tasks) || body.tasks.length > 500) return reject(res, 400, "La lista debe contener como máximo 500 tareas.");
      const tasks = [];
      for (const task of body.tasks) {
        if (!task || typeof task.title !== "string" || typeof task.done !== "boolean") {
          return reject(res, 400, "Una tarea tiene un formato no válido.");
        }
        const title = task.title.trim();
        if (!title || title.length > 120) return reject(res, 400, "Cada tarea debe tener entre 1 y 120 caracteres.");
        tasks.push({ title, done: task.done });
      }
      await fs.mkdir(path.dirname(tasksFile), { recursive: true });
      const temporary = tasksFile + "." + crypto.randomBytes(8).toString("hex") + ".tmp";
      await fs.writeFile(temporary, JSON.stringify(tasks, null, 2), { encoding: "utf8", mode: 0o600, flag: "wx" });
      await fs.rename(temporary, tasksFile);
      return send(res, 200, { saved: true, count: tasks.length, storage: "usb" });
    }

    if (url.pathname === "/api/moodle/status" && req.method === "GET") return send(res, 200, moodle.status());
    if (url.pathname === "/api/moodle/assignments" && req.method === "GET") {
      if (!moodle.connected) return reject(res, 409, "Conecta primero Moodle.");
      return send(res, 200, { assignments: await moodle.assignments() });
    }

    if (["POST", "PUT", "DELETE"].includes(req.method) && !checkAction(req)) {
      return reject(res, 403, "Acción local no autorizada. Recarga Trabajodor desde su dirección local.");
    }

    if (url.pathname === "/api/llm/start" && req.method === "POST") return send(res, 200, await modelManager.start());
    if (url.pathname === "/api/llm/stop" && req.method === "POST") return send(res, 200, await modelManager.stop());
    if (url.pathname === "/api/llm/chat" && req.method === "POST") {
      const body = await readJson(req);
      await modelManager.start();
      const result = await chatWithLocalModel({ messages: body.messages, baseUrl: modelManager.baseUrl, authorization: modelManager.authorization });
      return send(res, 200, result);
    }

    if (url.pathname === "/api/vm/prepare" && req.method === "POST") {
      const result = await vm.prepareDisk();
      return send(res, 200, result);
    }
    if (url.pathname === "/api/vm/start" && req.method === "POST") return send(res, 200, await vm.start());
    if (url.pathname === "/api/vm/stop" && req.method === "POST") return send(res, 200, await vm.stop());
    if (url.pathname === "/api/vm/installed" && req.method === "POST") return send(res, 200, await vm.markInstalled());

    if (url.pathname === "/api/vm/ticket" && req.method === "GET") {
      if (!hasLocalSession(req)) return reject(res, 403, "Abre Trabajodor desde la dirección local para crear una conexión.");
      const vncPort = vm.getVncPort();
      if (!vncPort) return reject(res, 409, "El ordenador Linux no está encendido.");
      const ticket = crypto.randomBytes(24).toString("base64url");
      tickets.set(ticket, { vncPort, expires: Date.now() + 30000 });
      return send(res, 200, { ticket });
    }

    if (url.pathname === "/api/agent/drafts" && req.method === "GET") {
      const entries = await fs.readdir(draftsDir, { withFileTypes: true }).catch((error) => {
        if (error.code === "ENOENT") return [];
        throw error;
      });
      const drafts = [];
      for (const entry of entries) {
        if (!entry.isFile() || !/^draft-(?:[0-9]{1,14}|manual-[0-9]{13})\.md$/.test(entry.name)) continue;
        const fullPath = path.join(draftsDir, entry.name);
        const info = await fs.stat(fullPath).catch(() => null);
        if (info?.isFile() && info.size <= 100 * 1024) drafts.push({ name: entry.name, size: info.size, modifiedAt: info.mtimeMs });
      }
      drafts.sort((a, b) => b.modifiedAt - a.modifiedAt);
      return send(res, 200, { drafts });
    }
    const savedDraft = url.pathname.match(/^\/api\/agent\/drafts\/([^/]+)$/);
    if (savedDraft && req.method === "GET") {
      let name;
      try { name = decodeURIComponent(savedDraft[1]); } catch { return reject(res, 400, "Nombre de borrador no válido."); }
      if (!/^draft-(?:[0-9]{1,14}|manual-[0-9]{13})\.md$/.test(name)) return reject(res, 400, "Nombre de borrador no válido.");
      const fullPath = path.join(draftsDir, name);
      const info = await fs.lstat(fullPath).catch(() => null);
      if (!info?.isFile() || info.size > 100 * 1024) return reject(res, 404, "No encuentro ese borrador.");
      return send(res, 200, { name, content: await fs.readFile(fullPath, "utf8") });
    }
    if (url.pathname === "/api/agent/drafts" && req.method === "POST") {
      const body = await readJson(req);
      const name = String(body.name || "");
      const content = body.content;
      if (!/^draft-(?:[0-9]{1,14}|manual-[0-9]{13})\.md$/.test(name)) return reject(res, 400, "Nombre de borrador no válido.");
      if (typeof content !== "string" || content.trim().length < 10 || Buffer.byteLength(content, "utf8") > 100 * 1024) {
        return reject(res, 413, "El borrador debe tener texto y no superar 100 KB.");
      }
      await fs.mkdir(draftsDir, { recursive: true });
      const target = path.join(draftsDir, name);
      const temporary = target + "." + crypto.randomBytes(8).toString("hex") + ".tmp";
      await fs.writeFile(temporary, content, { encoding: "utf8", mode: 0o600, flag: "wx" });
      await fs.rename(temporary, target);
      return send(res, 200, { saved: true, name, size: Buffer.byteLength(content, "utf8") });
    }

    if (url.pathname === "/api/moodle/connect" && req.method === "POST") {
      const body = await readJson(req);
      return send(res, 200, await moodle.connect(body.url, body.token));
    }
    if (url.pathname === "/api/moodle/disconnect" && req.method === "POST") {
      moodle.disconnect();
      return send(res, 200, moodle.status());
    }
    if (url.pathname === "/api/agent/generate" && req.method === "POST") {
      const body = await readJson(req);
      const assignment = body.assignmentId ? moodle.findAssignment(body.assignmentId) : null;
      if (body.assignmentId && !assignment) return reject(res, 404, "No encuentro esa actividad. Actualiza la lista de Moodle.");
      await modelManager.start();
      const result = await generateAssignmentDraft({
        task: body.task,
        assignment,
        baseUrl: modelManager.baseUrl,
        authorization: modelManager.authorization,
      });
      return send(res, 200, result);
    }

    if (!url.pathname.startsWith("/api/") && (req.method === "GET" || req.method === "HEAD")) {
      return await staticFile(req, res, url.pathname);
    }
    return reject(res, 404, "Ruta no encontrada.");
  } catch (error) {
    const status = Number(error.status) || (error.message?.includes("no responde") ? 503 : 400);
    return reject(res, status, String(error.message || "Error interno.").slice(0, 1000));
  }
});

server.on("upgrade", (req, socket, head) => {
  const deny = () => { socket.write("HTTP/1.1 403 Forbidden\r\nConnection: close\r\n\r\n"); socket.destroy(); };
  let url;
  try { url = new URL(req.url, ORIGIN); } catch { return deny(); }
  if (!checkLocal(req) || req.headers.origin !== ORIGIN || url.pathname !== "/api/vm/socket") return deny();
  const ticket = url.searchParams.get("ticket");
  const entry = tickets.get(ticket);
  tickets.delete(ticket);
  if (!entry || entry.expires < Date.now() || !vm.getVncPort() || entry.vncPort !== vm.getVncPort()) return deny();
  wss.handleUpgrade(req, socket, head, (ws) => {
    const tcp = net.createConnection({ host: "127.0.0.1", port: entry.vncPort });
    let closed = false;
    const finish = () => {
      if (closed) return;
      closed = true;
      tcp.destroy();
      if (ws.readyState === ws.OPEN) ws.close();
    };
    tcp.once("error", finish);
    tcp.once("close", finish);
    ws.on("message", (data, binary) => {
      if (!binary || tcp.destroyed || data.length > 1024 * 1024) return finish();
      if (!tcp.write(data)) ws.pause();
    });
    tcp.on("drain", () => ws.resume());
    tcp.on("data", (data) => {
      if (ws.readyState !== ws.OPEN) return finish();
      if (ws.bufferedAmount > 4 * 1024 * 1024) return finish();
      ws.send(data, { binary: true }, (error) => { if (error) finish(); });
    });
    ws.once("close", finish);
    ws.once("error", finish);
  });
});

const purge = setInterval(() => {
  const now = Date.now();
  for (const [key, value] of tickets) if (value.expires < now) tickets.delete(key);
}, 10000);
purge.unref();

server.listen(PORT, HOST, () => {
  console.log(`Trabajodor local disponible en ${ORIGIN}`);
  console.log("El servicio solo escucha en 127.0.0.1; no se publica en la red.");
});

async function shutdown() {
  clearInterval(purge);
  const vmResult = await vm.stop().catch(() => null);
  if (vmResult?.stopping) await vm.forceStop().catch(() => {});
  await modelManager.stop().catch(() => {});
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(1), 25000).unref();
}
process.once("SIGINT", shutdown);
process.once("SIGTERM", shutdown);
