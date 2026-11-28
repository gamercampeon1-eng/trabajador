const byId = (id) => document.getElementById(id);
const TASKS_KEY = "trabajodor.tasks.v1";
const MAX_TASKS = 500;
const MAX_TASK_TITLE = 120;
let storageAvailable = true;

const views = {
  workspace: ["Mi espacio", "¿Qué vamos a construir hoy?"],
  tasks: ["Tareas", "Organiza el siguiente paso."],
  files: ["Archivos", "Los archivos todavía no están conectados."],
  robotics: ["Robótica", "Prepara aquí tus proyectos y prácticas."],
  computer: ["Ordenador Linux", "Tu Linux virtual local."],
  moodle: ["Ayudante Moodle", "Prepara y revisa tus actividades con IA local."]
};

const unavailableViews = {
  files: {
    title: "Archivos aún no conectados",
    body: "Esta versión no tiene almacenamiento de archivos ni sincronización. No se ha subido ningún archivo."
  },
  robotics: {
    title: "Herramientas de robótica",
    body: "El espacio de robótica todavía está en preparación. Aún no ejecuta simulaciones ni controla dispositivos."
  }
};

function openStatusDialog(title, body) {
  byId("status-dialog").querySelector("h2").textContent = title;
  byId("status-dialog").querySelector(".dialog-note").textContent = body;
  byId("status-dialog").showModal();
}

document.querySelectorAll("[data-view]").forEach((button) => {
  button.addEventListener("click", () => {
    const view = button.dataset.view;
    if (!views[view]) return;
    document.querySelectorAll(".nav-item").forEach((item) => {
      const active = item.dataset.view === view;
      item.classList.toggle("active", active);
      if (active) item.setAttribute("aria-current", "page");
      else item.removeAttribute("aria-current");
    });
    byId("crumb-current").textContent = views[view][0];
    byId("page-title").textContent = views[view][1];
    const dedicated = view === "computer" || view === "moodle";
    document.querySelectorAll("[data-home-view]").forEach((element) => { element.hidden = dedicated; });
    byId("vm-view").hidden = view !== "computer";
    byId("moodle-view").hidden = view !== "moodle";
    if (view === "workspace") document.querySelector(".welcome").scrollIntoView({ behavior: "smooth", block: "start" });
    else if (view === "tasks") {
      byId("task-panel").scrollIntoView({ behavior: "smooth", block: "center" });
      byId("add-task").focus({ preventScroll: true });
    } else if (view === "computer") refreshVmStatus();
    else if (view === "moodle") { refreshOllamaStatus(); refreshMoodleStatus(); }
    else if (unavailableViews[view]) openStatusDialog(unavailableViews[view].title, unavailableViews[view].body);
  });
});
byId("status-details").addEventListener("click", () => document.querySelector('[data-view="computer"]').click());
byId("close-dialog").addEventListener("click", () => byId("status-dialog").close());

byId("clear-completed").addEventListener("click", () => {
  tasks = tasks.filter((task) => !task.done);
  saveTasks(tasks);
  renderTasks();
});

byId("add-task").addEventListener("click", () => {
  const form = byId("task-form");
  form.hidden = !form.hidden;
  if (!form.hidden) byId("task-input").focus();
});

function readTasks() {
  try {
    const parsed = JSON.parse(localStorage.getItem(TASKS_KEY) || "[]");
    if (!Array.isArray(parsed)) return [];
    return parsed
      .filter((task) => task && typeof task.title === "string" && typeof task.done === "boolean")
      .slice(0, MAX_TASKS)
      .map((task) => ({ title: task.title.trim().slice(0, MAX_TASK_TITLE), done: task.done }))
      .filter((task) => task.title.length > 0);
  } catch {
    storageAvailable = false;
    return [];
  }
}

function saveTasks(tasks) {
  try {
    localStorage.setItem(TASKS_KEY, JSON.stringify(tasks));
    storageAvailable = true;
    return true;
  } catch {
    storageAvailable = false;
    return false;
  }
}

let tasks = readTasks();
function renderTasks() {
  const completed = tasks.filter((task) => task.done).length;
  const pending = tasks.length - completed;
  const summary = `${pending} pendiente${pending === 1 ? "" : "s"} · ${completed} completada${completed === 1 ? "" : "s"}`;
  byId("task-summary").textContent = storageAvailable ? summary : `${summary} · No se pudo guardar en este navegador`;
  byId("clear-completed").hidden = completed === 0;
  const list = byId("task-list");
  list.replaceChildren();
  if (!tasks.length) {
    const empty = document.createElement("li");
    empty.className = "empty-state";
    empty.textContent = "Todavía no hay tareas. Añade la primera.";
    list.append(empty);
    return;
  }
  tasks.forEach((task, index) => {
    const item = document.createElement("li");
    item.className = "task-row" + (task.done ? " done" : "");
    const checkbox = document.createElement("input");
    checkbox.type = "checkbox";
    checkbox.checked = task.done;
    checkbox.setAttribute("aria-label", "Marcar tarea como completada");
    checkbox.addEventListener("change", () => {
      tasks[index].done = checkbox.checked;
      saveTasks(tasks);
      renderTasks();
    });
    const label = document.createElement("span");
    label.textContent = task.title;
    const remove = document.createElement("button");
    remove.type = "button";
    remove.className = "remove-task";
    remove.textContent = "Quitar";
    remove.setAttribute("aria-label", "Quitar tarea: " + task.title);
    remove.addEventListener("click", () => {
      tasks.splice(index, 1);
      saveTasks(tasks);
      renderTasks();
    });
    item.append(checkbox, label, remove);
    list.append(item);
  });
}
renderTasks();

byId("task-form").addEventListener("submit", (event) => {
  event.preventDefault();
  const input = byId("task-input");
  const title = input.value.trim();
  if (!title) return;
  if (tasks.length >= MAX_TASKS) {
    input.setCustomValidity(`Máximo ${MAX_TASKS} tareas para mantener la app ligera.`);
    input.reportValidity();
    input.setCustomValidity("");
    return;
  }
  tasks.push({ title: title.slice(0, MAX_TASK_TITLE), done: false });
  saveTasks(tasks);
  renderTasks();
  input.value = "";
  input.focus();
});

byId("chat-form").addEventListener("submit", (event) => {
  event.preventDefault();
  const input = byId("chat-input");
  const text = input.value.trim();
  if (!text) return;
  addMessage(text, "user-message");
  addMessage("Este chat aún es una demostración y no está conectado a una IA. Tu mensaje no se ha enviado a ningún servidor.", "assistant-message");
  input.value = "";
});


async function apiRequest(path, options = {}) {
  const response = await fetch(path, {
    credentials: "same-origin", ...options,
    headers: { ...(options.body ? { "Content-Type": "application/json" } : {}), ...(options.headers || {}) }
  });
  const result = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(result.error && result.error.message ? result.error.message : "Error HTTP " + response.status);
  return result;
}

let vmRfb = null;
let vmState = null;
let moodleAssignments = [];
let lastDraft = "";

function setStatus(id, text, state = "neutral") {
  const element = byId(id);
  if (!element) return;
  element.textContent = text;
  element.dataset.state = state;
}

function disconnectVmDisplay() {
  if (vmRfb) {
    try { vmRfb.disconnect(); } catch { /* ya desconectado */ }
    vmRfb = null;
  }
  byId("vm-screen").replaceChildren();
  byId("vm-placeholder").hidden = false;
}

async function connectVmDisplay() {
  if (vmRfb) return;
  const ticketData = await apiRequest("/api/vm/ticket");
  const imported = await import("/vendor/novnc/core/rfb.js");
  const RFB = imported.default;
  const screen = byId("vm-screen");
  vmRfb = new RFB(screen, "ws://127.0.0.1:4179/api/vm/socket?ticket=" + encodeURIComponent(ticketData.ticket));
  vmRfb.scaleViewport = true;
  vmRfb.resizeSession = true;
  vmRfb.showDotCursor = true;
  vmRfb.background = "#080d17";
  vmRfb.addEventListener("connect", () => {
    byId("vm-placeholder").hidden = true;
    setStatus("vm-status", "Linux conectado", "good");
    byId("vm-help").textContent = "Escritorio Linux conectado. Usa el teclado y el ratón dentro de la pantalla.";
  });
  vmRfb.addEventListener("disconnect", (event) => {
    vmRfb = null;
    byId("vm-placeholder").hidden = false;
    byId("vm-placeholder").querySelector("b").textContent = "Conexión Linux cerrada";
    byId("vm-placeholder").querySelector("span:last-child").textContent = event.detail && event.detail.clean ? "La sesión VNC se ha cerrado." : "Comprueba si la máquina sigue encendida y vuelve a conectar.";
    setStatus("vm-status", "Desconectado", "neutral");
  });
}

async function refreshVmStatus() {
  try {
    vmState = await apiRequest("/api/vm/status");
    const running = vmState.running;
    setStatus("vm-status", running ? (vmState.vncReady ? "Linux encendido" : "Iniciando pantalla…") : "Linux apagado", running ? "good" : "neutral");
    byId("vm-start").disabled = running || !vmState.qemuAvailable || !vmState.qemuImgAvailable || (!vmState.isoExists && !vmState.installed);
    byId("vm-stop").disabled = !running;
    byId("vm-installed").hidden = !running || vmState.installed;
    byId("vm-resources").textContent = "RAM: 4 GB · CPU: 4 núcleos · Disco virtual: " + (vmState.diskExists ? "32 GB (dinámico)" : "no creado");
    if (running) {
      byId("vm-help").textContent = vmState.installed
        ? "La máquina virtual está encendida. El disco virtual conserva tus archivos entre sesiones."
        : "Instalador iniciado. Instala Debian con el entorno de escritorio XFCE; después pulsa «Ya instalé Debian».";
      try { await connectVmDisplay(); } catch (error) { byId("vm-help").textContent = error.message; }
    } else {
      disconnectVmDisplay();
      byId("vm-help").textContent = vmState.reason || (vmState.installed ? "Linux está listo. Pulsa Iniciar Linux." : "Primera ejecución: instala Debian y selecciona XFCE. Ejecuta PREPARAR_LINUX.bat si todavía falta la ISO.");
    }
  } catch (error) {
    setStatus("vm-status", "Servicio local no iniciado", "bad");
    byId("vm-start").disabled = true;
    byId("vm-stop").disabled = true;
    byId("vm-installed").hidden = true;
    byId("vm-help").textContent = "Abre Trabajodor con INICIAR_TRABAJODOR.bat; no abras index.html directamente. " + error.message;
    disconnectVmDisplay();
  }
}

byId("vm-refresh").addEventListener("click", refreshVmStatus);
byId("vm-start").addEventListener("click", async () => {
  byId("vm-start").disabled = true;
  setStatus("vm-status", "Iniciando…", "neutral");
  byId("vm-help").textContent = "Arrancando QEMU y preparando la pantalla Linux…";
  try { await apiRequest("/api/vm/start", { method: "POST", body: "{}" }); await refreshVmStatus(); }
  catch (error) { setStatus("vm-status", "No se pudo iniciar", "bad"); byId("vm-help").textContent = error.message; byId("vm-start").disabled = false; }
});
byId("vm-stop").addEventListener("click", async () => {
  byId("vm-stop").disabled = true;
  byId("vm-help").textContent = "Solicitando al sistema Linux que se apague correctamente…";
  try { await apiRequest("/api/vm/stop", { method: "POST", body: "{}" }); await refreshVmStatus(); }
  catch (error) { byId("vm-help").textContent = error.message; }
});
byId("vm-installed").addEventListener("click", async () => {
  if (!window.confirm("¿Has terminado la instalación de Debian XFCE y has entrado en su escritorio?")) return;
  try { await apiRequest("/api/vm/installed", { method: "POST", body: "{}" }); await refreshVmStatus(); }
  catch (error) { byId("vm-help").textContent = error.message; }
});

async function refreshOllamaStatus() {
  try {
    const result = await apiRequest("/api/ollama/status");
    if (!result.available) {
      setStatus("ollama-status", "Ollama desconectado", "bad");
      byId("moodle-message").textContent = result.reason;
      return;
    }
    const model = byId("agent-model").value.trim();
    const found = result.models.some((name) => name === model || name.startsWith(model + ":"));
    setStatus("ollama-status", found ? "IA local preparada" : "Modelo no instalado", found ? "good" : "warning");
    byId("moodle-message").textContent = found
      ? "Ollama está listo. Modelo disponible: " + model + "."
      : "Ollama está activo, pero no encuentro " + model + ". Modelos instalados: " + (result.models.join(", ") || "ninguno") + ".";
  } catch (error) {
    setStatus("ollama-status", "Servicio local no iniciado", "bad");
    byId("moodle-message").textContent = error.message;
  }
}

async function refreshMoodleStatus() {
  try {
    const status = await apiRequest("/api/moodle/status");
    setStatus("moodle-status", status.connected ? "Conectado: " + status.siteName : "Desconectado", status.connected ? "good" : "neutral");
    byId("moodle-disconnect").disabled = !status.connected;
    byId("moodle-load").disabled = !status.connected;
  } catch { setStatus("moodle-status", "Abre Trabajodor local", "bad"); }
}

byId("moodle-connect").addEventListener("click", async () => {
  const url = byId("moodle-url").value.trim();
  const tokenInput = byId("moodle-token");
  const token = tokenInput.value;
  byId("moodle-message").textContent = "Comprobando conexión segura con Moodle…";
  byId("moodle-connect").disabled = true;
  try {
    const status = await apiRequest("/api/moodle/connect", { method: "POST", body: JSON.stringify({ url, token }) });
    tokenInput.value = "";
    setStatus("moodle-status", "Conectado: " + status.siteName, "good");
    byId("moodle-message").textContent = "Conexión correcta como " + (status.username || "usuario Moodle") + ". El token solo se mantiene en memoria mientras Trabajodor esté abierto.";
    byId("moodle-disconnect").disabled = false;
    byId("moodle-load").disabled = false;
    await loadMoodleAssignments();
  } catch (error) {
    tokenInput.value = "";
    byId("moodle-message").textContent = error.message;
    setStatus("moodle-status", "Error de conexión", "bad");
  } finally { byId("moodle-connect").disabled = false; }
});

async function loadMoodleAssignments() {
  try {
    const result = await apiRequest("/api/moodle/assignments");
    moodleAssignments = result.assignments || [];
    const select = byId("moodle-assignments");
    select.replaceChildren();
    const first = document.createElement("option");
    first.value = "";
    first.textContent = moodleAssignments.length ? "Selecciona una actividad" : "No hay tareas disponibles";
    select.append(first);
    for (const assignment of moodleAssignments) {
      const option = document.createElement("option");
      option.value = String(assignment.id);
      option.textContent = assignment.course + " — " + assignment.name;
      select.append(option);
    }
    select.disabled = moodleAssignments.length === 0;
    byId("moodle-assignment-info").textContent = "Se han cargado " + moodleAssignments.length + " actividades.";
  } catch (error) { byId("moodle-message").textContent = error.message; }
}

byId("moodle-load").addEventListener("click", loadMoodleAssignments);
byId("moodle-disconnect").addEventListener("click", async () => {
  try {
    await apiRequest("/api/moodle/disconnect", { method: "POST", body: "{}" });
    moodleAssignments = [];
    byId("moodle-assignments").replaceChildren(new Option("Conecta Moodle para cargar actividades", ""));
    byId("moodle-assignments").disabled = true;
    byId("moodle-assignment-info").textContent = "Todavía no hay ninguna actividad seleccionada.";
    setStatus("moodle-status", "Desconectado", "neutral");
    byId("moodle-disconnect").disabled = true;
    byId("moodle-load").disabled = true;
    byId("moodle-message").textContent = "Token eliminado de la memoria de Trabajodor.";
  } catch (error) { byId("moodle-message").textContent = error.message; }
});
byId("moodle-assignments").addEventListener("change", () => {
  const assignment = moodleAssignments.find((item) => String(item.id) === byId("moodle-assignments").value);
  if (!assignment) { byId("moodle-assignment-info").textContent = "Todavía no hay ninguna actividad seleccionada."; return; }
  const due = assignment.dueDate ? new Date(assignment.dueDate * 1000).toLocaleString("es-ES") : "Sin fecha indicada";
  byId("moodle-assignment-info").textContent = assignment.course + " · " + assignment.name + "\nEntrega: " + due + "\n\n" + assignment.intro.slice(0, 5000);
});

byId("agent-generate").addEventListener("click", async () => {
  const task = byId("agent-task").value.trim();
  const assignmentId = byId("moodle-assignments").value;
  if (!task && !assignmentId) {
    byId("agent-output").textContent = "Selecciona una actividad de Moodle o pega el enunciado.";
    return;
  }
  const assignment = moodleAssignments.find((item) => String(item.id) === assignmentId);
  const fullTask = [assignment ? "Curso: " + assignment.course + "\nActividad: " + assignment.name + "\nEnunciado de Moodle:\n" + assignment.intro : "", task].filter(Boolean).join("\n\nInformación adicional del estudiante:\n");
  byId("agent-generate").disabled = true;
  byId("agent-output").textContent = "El modelo local está trabajando. La primera respuesta puede tardar mientras carga el modelo…";
  try {
    const result = await apiRequest("/api/agent/generate", {
      method: "POST",
      body: JSON.stringify({ task: fullTask, assignmentId: assignmentId || undefined, model: byId("agent-model").value.trim() })
    });
    lastDraft = result.answer;
    byId("agent-output").textContent = lastDraft;
    byId("agent-copy").disabled = false;
    byId("agent-download").disabled = false;
    setStatus("ollama-status", "Borrador generado · " + result.model, "good");
  } catch (error) {
    lastDraft = "";
    byId("agent-output").textContent = "No se pudo generar el trabajo.\n\n" + error.message;
    byId("agent-copy").disabled = true;
    byId("agent-download").disabled = true;
    await refreshOllamaStatus();
  } finally { byId("agent-generate").disabled = false; }
});

byId("agent-copy").addEventListener("click", async () => {
  if (!lastDraft) return;
  try { await navigator.clipboard.writeText(lastDraft); byId("agent-copy").textContent = "Copiado"; }
  catch { byId("agent-output").textContent = lastDraft + "\n\n(No se pudo copiar automáticamente. Selecciona el texto y cópialo.)"; }
});
byId("agent-download").addEventListener("click", () => {
  if (!lastDraft) return;
  const blob = new Blob([lastDraft], { type: "text/markdown;charset=utf-8" });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = "trabajodor-borrador-moodle.md";
  anchor.click();
  URL.revokeObjectURL(url);
});
byId("agent-model").addEventListener("change", refreshOllamaStatus);

refreshVmStatus();

function addMessage(text, className) {
  const message = document.createElement("div");
  message.className = "message " + className;
  message.textContent = text;
  byId("chat-log").append(message);
  byId("chat-log").scrollTop = byId("chat-log").scrollHeight;
}
