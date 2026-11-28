import dns from "node:dns/promises";
import net from "node:net";

export function isPrivateAddress(address) {
  const family = net.isIP(address);
  if (family === 4) {
    const [a, b] = address.split(".").map(Number);
    return a === 10 || a === 127 || a === 0 || (a === 169 && b === 254)
      || (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168)
      || (a === 100 && b >= 64 && b <= 127) || a >= 224;
  }
  if (family === 6) {
    const value = address.toLowerCase();
    return value === "::1" || value === "::" || value.startsWith("fc") || value.startsWith("fd")
      || value.startsWith("fe80:") || value.startsWith("::ffff:127.")
      || value.startsWith("::ffff:10.") || value.startsWith("::ffff:192.168.");
  }
  return true;
}

async function validateMoodleUrl(input) {
  let url;
  try { url = new URL(input); } catch { throw new Error("La dirección de Moodle no es válida."); }
  if (url.protocol !== "https:" || url.username || url.password || url.search || url.hash) {
    throw new Error("Por seguridad, Moodle debe usar HTTPS y no incluir usuario, contraseña, parámetros ni fragmentos en la dirección.");
  }
  if (url.hostname === "localhost" || url.hostname.endsWith(".localhost") || url.hostname.endsWith(".local") || url.hostname.endsWith(".internal")) {
    throw new Error("No se permiten direcciones locales en la conexión Moodle.");
  }
  const records = await dns.lookup(url.hostname, { all: true, verbatim: true });
  if (!records.length || records.some((item) => isPrivateAddress(item.address))) {
    throw new Error("El servidor Moodle debe resolver a una dirección pública.");
  }
  url.pathname = url.pathname.replace(/\/+$/, "");
  return url;
}

function flattenAssignments(payload) {
  const rows = [];
  for (const course of payload?.courses || []) {
    for (const assignment of course.assignments || []) {
      rows.push({
        id: Number(assignment.id),
        courseId: Number(course.id),
        course: String(course.fullname || course.shortname || "Curso"),
        name: String(assignment.name || "Actividad"),
        intro: stripHtml(String(assignment.intro || "")),
        dueDate: Number(assignment.duedate || 0),
        url: typeof assignment.nosubmissions === "boolean" ? null : null,
        attachments: Array.isArray(assignment.introattachments)
          ? assignment.introattachments.map((item) => ({ name: String(item.filename || "Adjunto"), url: String(item.fileurl || "") }))
          : [],
      });
    }
  }
  return rows;
}

export function stripHtml(value) {
  return value
    .replace(/<\/(p|div|li|h[1-6]|tr)>/gi, "\n")
    .replace(/<br\s*\/?>/gi, "\n")
    .replace(/<[^>]*>/g, " ")
    .replace(/&nbsp;/gi, " ")
    .replace(/&amp;/gi, "&")
    .replace(/&lt;/gi, "<")
    .replace(/&gt;/gi, ">")
    .replace(/&quot;/gi, '"')
    .replace(/&#39;/gi, "'")
    .replace(/[ \t]+/g, " ")
    .replace(/\n\s*\n\s*\n/g, "\n\n")
    .trim();
}

export class MoodleConnector {
  constructor() {
    this.baseUrl = null;
    this.token = null;
    this.site = null;
    this.assignmentsCache = [];
  }

  get connected() { return Boolean(this.baseUrl && this.token); }

  status() {
    return { connected: this.connected, siteName: this.site?.sitename || null, username: this.site?.username || null };
  }

  disconnect() {
    this.baseUrl = null;
    this.token = null;
    this.site = null;
    this.assignmentsCache = [];
  }

  async connect(baseUrl, token) {
    if (typeof token !== "string" || token.trim().length < 10 || token.length > 512) {
      throw new Error("El token de Moodle no parece válido.");
    }
    const url = await validateMoodleUrl(baseUrl);
    const previous = { baseUrl: this.baseUrl, token: this.token, site: this.site };
    this.baseUrl = url;
    this.token = token.trim();
    try {
      const site = await this.call("core_webservice_get_site_info", {});
      if (site?.errorcode || !site?.sitename) throw new Error(site?.message || "Moodle no devolvió información del sitio.");
      this.site = { sitename: String(site.sitename), username: String(site.username || "") };
      return this.status();
    } catch (error) {
      this.baseUrl = previous.baseUrl;
      this.token = previous.token;
      this.site = previous.site;
      throw error;
    }
  }

  async call(functionName, params = {}) {
    if (!this.connected) throw new Error("Conecta primero tu cuenta de Moodle.");
    if (!/^[a-z][a-z0-9_]{2,100}$/.test(functionName)) throw new Error("Función Moodle no permitida.");
    const url = new URL(this.baseUrl.href.replace(/\/+$/, "") + "/webservice/rest/server.php");
    url.searchParams.set("wstoken", this.token);
    url.searchParams.set("wsfunction", functionName);
    url.searchParams.set("moodlewsrestformat", "json");
    const body = new URLSearchParams();
    for (const [key, value] of Object.entries(params)) {
      if (Array.isArray(value)) value.forEach((item, index) => body.set(`${key}[${index}]`, String(item)));
      else if (value !== undefined && value !== null) body.set(key, String(value));
    }
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 15000);
    try {
      const response = await fetch(url, {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body,
        redirect: "error",
        signal: controller.signal,
      });
      if (!response.ok) throw new Error(`Moodle respondió HTTP ${response.status}.`);
      const result = await response.json();
      if (result?.exception || result?.errorcode) {
        throw new Error(String(result.message || result.errorcode || "Moodle rechazó la petición.").slice(0, 500));
      }
      return result;
    } catch (error) {
      if (error.name === "AbortError") throw new Error("Moodle tardó demasiado en responder.");
      throw error;
    } finally { clearTimeout(timeout); }
  }

  async assignments() {
    const payload = await this.call("mod_assign_get_assignments");
    this.assignmentsCache = flattenAssignments(payload);
    return this.assignmentsCache;
  }

  findAssignment(id) {
    return this.assignmentsCache.find((item) => item.id === Number(id)) || null;
  }
}

export async function ollamaStatus({ baseUrl = "http://127.0.0.1:11434" } = {}) {
  try {
    const response = await fetch(new URL("/api/tags", baseUrl), { signal: AbortSignal.timeout(2500) });
    if (!response.ok) return { available: false, models: [], reason: `Ollama respondió HTTP ${response.status}.` };
    const data = await response.json();
    return { available: true, models: (data.models || []).map((item) => item.name).filter(Boolean) };
  } catch {
    return { available: false, models: [], reason: "Ollama no responde en este PC. Inicia Ollama para usar el agente local." };
  }
}

export async function generateAssignmentDraft({ task, assignment, model = "qwen3:8b", baseUrl = "http://127.0.0.1:11434" }) {
  const description = [assignment?.intro || "", String(task || "")]
    .map((item) => item.trim()).filter(Boolean).join("\n\nInformación adicional del estudiante:\n");
  if (description.length < 10) throw new Error("Pega el enunciado o selecciona una actividad de Moodle.");
  if (description.length > 24000) throw new Error("El enunciado supera el límite local de 24.000 caracteres.");
  if (!/^[a-zA-Z0-9._:-]{1,100}$/.test(model)) throw new Error("Nombre de modelo no válido.");
  const heading = assignment
    ? `Curso: ${assignment.course}\nActividad: ${assignment.name}\nFecha de entrega indicada por Moodle: ${assignment.dueDate ? new Date(assignment.dueDate * 1000).toLocaleString("es-ES") : "No indicada"}\n\n`
    : "";
  const system = [
    "Eres un tutor académico y asistente de estudio en español.",
    "Ayuda a resolver la actividad usando el enunciado y los materiales que el estudiante proporciona.",
    "Entrega un borrador bien organizado, explica el razonamiento y señala cualquier dato que falte.",
    "Adapta el nivel al lenguaje escolar; no inventes datos, citas, experimentos ni fuentes.",
    "Distingue claramente lo que se deduce del enunciado de cualquier supuesto.",
    "Incluye al final una sección breve llamada 'Comprueba antes de entregar' con puntos que el estudiante debe revisar y comprender.",
    "No afirmes que has enviado o entregado nada en Moodle. No intentes obtener ni pedir contraseñas.",
  ].join(" ");
  const prompt = `${heading}ENUNCIADO Y MATERIALES:\n${description}\n\nPrepara una propuesta completa y clara que pueda revisar y comprender. Resuelve los apartados en orden; cuando sea un ejercicio, muestra los pasos y el resultado.`;
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 180000);
  try {
    const response = await fetch(new URL("/api/chat", baseUrl), {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        model,
        stream: false,
        messages: [{ role: "system", content: system }, { role: "user", content: prompt }],
        options: { temperature: 0.25, num_ctx: 8192 },
      }),
      signal: controller.signal,
    });
    if (!response.ok) throw new Error(`Ollama respondió HTTP ${response.status}. Comprueba que tienes descargado el modelo ${model}.`);
    const data = await response.json();
    const answer = String(data?.message?.content || "").trim();
    if (!answer) throw new Error("El modelo no devolvió una respuesta.");
    return { model, answer, done: true };
  } catch (error) {
    if (error.name === "AbortError") throw new Error("El modelo ha tardado demasiado. Prueba otra vez o usa un modelo más pequeño.");
    throw error;
  } finally { clearTimeout(timeout); }
}
