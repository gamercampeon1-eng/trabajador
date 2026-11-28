const byId = (id) => document.getElementById(id);
const TASKS_KEY = "trabajodor.tasks.v1";
const MAX_TASKS = 500;
const MAX_TASK_TITLE = 120;
let storageAvailable = true;
let usbTaskStorage = false;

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
    else if (view === "moodle") { refreshLocalModelStatus(); refreshMoodleStatus(); refreshSavedDrafts(); }
    else if (unavailableViews[view]) openStatusDialog(unavailableViews[view].title, unavailableViews[view].body);
  });
});
byId("status-details").addEventListener("click", () => document.querySelector('[data-view="computer"]').click());
byId("close-dialog").addEventListener("click", () => byId("status-dialog").close());

byId("clear-completed").addEventListener("click", async () => {
  tasks = tasks.filter((task) => !task.done);
  await saveTasks(tasks);
  renderTasks();
});

byId("add-task").addEventListener("click", () => {
  const form = byId("task-form");
  form.hidden = !form.hidden;
  if (!form.hidden) byId("task-input").focus();
});

function normalizeTasks(value) {
  return Array.isArray(value)
    ? value.filter((task) => task && typeof task.title === "string" && typeof task.done === "boolean")
      .slice(0, MAX_TASKS)
      .map((task) => ({ title: task.title.trim().slice(0, MAX_TASK_TITLE), done: task.done }))
      .filter((task) => task.title.length > 0)
    : [];
}

function readTasks() {
  try {
    return normalizeTasks(JSON.parse(localStorage.getItem(TASKS_KEY) || "[]"));
  } catch {
    storageAvailable = false;
    return [];
  }
}

async function saveTasks(value) {
  try {
    if (usbTaskStorage) {
      await apiRequest("/api/tasks", { method: "PUT", body: JSON.stringify({ tasks: normalizeTasks(value) }) });
    } else {
      localStorage.setItem(TASKS_KEY, JSON.stringify(normalizeTasks(value)));
    }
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
  const summary = pending + " pendiente" + (pending === 1 ? "" : "s") + " · " + completed + " completada" + (completed === 1 ? "" : "s");
  const storageText = storageAvailable ? (usbTaskStorage ? " · guardadas en la USB" : " · guardadas en este navegador") : (usbTaskStorage ? " · error al guardar en la USB" : " · error al guardar");
  byId("task-summary").textContent = summary + storageText;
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
    checkbox.addEventListener("change", async () => {
      tasks[index].done = checkbox.checked;
      await saveTasks(tasks);
      renderTasks();
    });
    const label = document.createElement("span");
    label.textContent = task.title;
    const remove = document.createElement("button");
    remove.type = "button";
    remove.className = "remove-task";
    remove.textContent = "Quitar";
    remove.setAttribute("aria-label", "Quitar tarea: " + task.title);
    remove.addEventListener("click", async () => {
      tasks.splice(index, 1);
      await saveTasks(tasks);
      renderTasks();
    });
    item.append(checkbox, label, remove);
    list.append(item);
  });
}
renderTasks();

byId("task-form").addEventListener("submit", async (event) => {
  event.preventDefault();
  const input = byId("task-input");
  const title = input.value.trim();
  if (!title) return;
  if (tasks.length >= MAX_TASKS) {
    input.setCustomValidity("Máximo " + MAX_TASKS + " tareas para mantener la app ligera.");
    input.reportValidity();
    input.setCustomValidity("");
    return;
  }
  tasks.push({ title: title.slice(0, MAX_TASK_TITLE), done: false });
  await saveTasks(tasks);
  renderTasks();
  input.value = "";
  input.focus();
});

const chatHistory = [];
byId("chat-form").addEventListener("submit", async (event) => {
  event.preventDefault();
  const input = byId("chat-input");
  const message = input.value.trim();
  if (!message) return;
  addMessage(message, "user-message");
  input.value = "";
  input.disabled = true;
  const submit = byId("chat-form").querySelector("button");
  submit.disabled = true;
  const thinking = document.createElement("div");
  thinking.className = "message assistant-message";
  thinking.textContent = "La IA local está pensando…";
  byId("chat-log").append(thinking);
  chatHistory.push({ role: "user", content: message });
  try {
    const result = await apiRequest("/api/llm/chat", {
      method: "POST",
      body: JSON.stringify({ messages: chatHistory.slice(-8) })
    });
    chatHistory.push({ role: "assistant", content: result.answer });
    if (chatHistory.length > 8) chatHistory.splice(0, chatHistory.length - 8);
    thinking.textContent = result.answer;
    setStatus("llm-status", "IA local activa · " + result.model, "good");
  } catch (error) {
    thinking.textContent = "No se pudo conectar con la IA portable: " + error.message;
    chatHistory.pop();
  } finally {
    input.disabled = false;
    submit.disabled = false;
    input.focus();
    byId("chat-log").scrollTop = byId("chat-log").scrollHeight;
  }
});


async function loadTasksFromUsb() {
  const browserTasks = tasks.slice();
  try {
    const result = await apiRequest("/api/tasks");
    usbTaskStorage = true;
    const usbTasks = normalizeTasks(result.tasks);
    if (!usbTasks.length && browserTasks.length) {
      tasks = browserTasks;
      await saveTasks(tasks);
    } else {
      tasks = usbTasks;
      storageAvailable = true;
    }
    renderTasks();
  } catch {
    usbTaskStorage = false;
    renderTasks();
  }
}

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
    const accelLabel = vmState.acceleration === "kvm" ? "KVM acelerado" : vmState.acceleration === "tcg" ? "emulación por software (lenta)" : vmState.acceleration.toUpperCase();
    byId("vm-resources").textContent = "RAM: " + (vmState.memoryMb / 1024).toFixed(1) + " GB · CPU: " + vmState.cpus + " · " + accelLabel + " · Disco: " + (vmState.diskExists ? "32 GB dinámicos" : "no creado");
    if (running) {
      byId("vm-help").textContent = vmState.installed
        ? "La máquina virtual está encendida. El disco virtual conserva tus archivos entre sesiones."
        : "Instalador iniciado. Instala Debian con el entorno de escritorio XFCE; después pulsa «Ya instalé Debian».";
      try { await connectVmDisplay(); } catch (error) { byId("vm-help").textContent = error.message; }
    } else {
      disconnectVmDisplay();
      byId("vm-help").textContent = vmState.reason || (vmState.installed ? "Linux está listo. Pulsa Iniciar Linux." : "Primera ejecución: instala Debian y selecciona XFCE. Ejecuta PREPARAR_EDUCAANDOS.sh desde el USB si todavía falta la ISO.");
      if (vmState.acceleration === "tcg") byId("vm-help").textContent += " Este equipo no permite acceso KVM; el escritorio puede ir lento.";
    }
  } catch (error) {
    setStatus("vm-status", "Servicio local no iniciado", "bad");
    byId("vm-start").disabled = true;
    byId("vm-stop").disabled = true;
    byId("vm-installed").hidden = true;
    byId("vm-help").textContent = "En EducaAndOS usa INICIAR_EDUCAANDOS.sh; no abras index.html directamente. " + error.message;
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

async function refreshLocalModelStatus() {
  try {
    const status = await apiRequest("/api/llm/status");
    setStatus("llm-status",
      status.running ? "IA encendida · Qwen3 4B" : status.available ? "IA lista · se enciende al usarla" : "IA portable no preparada",
      status.running ? "good" : status.available ? "warning" : "bad");
    byId("llm-start").disabled = !status.available || status.running;
    byId("llm-stop").disabled = !status.running;
    if (!status.available) byId("moodle-message").textContent = status.reason || "Ejecuta PREPARAR_EDUCAANDOS.sh desde el USB.";
    else if (!status.running) byId("moodle-message").textContent = "Qwen3 4B está en la USB. Trabajodor lo iniciará automáticamente cuando lo uses.";
  } catch (error) {
    setStatus("llm-status", "Servicio local no iniciado", "bad");
    byId("llm-start").disabled = true;
    byId("llm-stop").disabled = true;
    byId("moodle-message").textContent = error.message;
  }
}

byId("llm-start").addEventListener("click", async () => {
  byId("llm-start").disabled = true;
  setStatus("llm-status", "Encendiendo Qwen3 4B…", "warning");
  byId("moodle-message").textContent = "Cargando el modelo desde la memoria USB. La primera vez puede tardar un poco.";
  try {
    await apiRequest("/api/llm/start", { method: "POST", body: "{}" });
    await refreshLocalModelStatus();
  } catch (error) {
    byId("moodle-message").textContent = error.message;
    setStatus("llm-status", "No se pudo iniciar", "bad");
    byId("llm-start").disabled = false;
  }
});
byId("llm-stop").addEventListener("click", async () => {
  byId("llm-stop").disabled = true;
  try { await apiRequest("/api/llm/stop", { method: "POST", body: "{}" }); await refreshLocalModelStatus(); }
  catch (error) { byId("moodle-message").textContent = error.message; }
});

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
  byId("moodle-load").disabled = true;
  try {
    const result = await apiRequest("/api/moodle/assignments");
    moodleAssignments = (result.assignments || []).slice().sort((a, b) => (a.dueDate || Number.MAX_SAFE_INTEGER) - (b.dueDate || Number.MAX_SAFE_INTEGER));
    const select = byId("moodle-assignments");
    select.replaceChildren();
    const first = document.createElement("option");
    first.value = "";
    first.textContent = moodleAssignments.length ? "Selecciona una actividad" : "No hay tareas disponibles";
    select.append(first);
    for (const assignment of moodleAssignments) {
      const option = document.createElement("option");
      option.value = String(assignment.id);
      const due = assignment.dueDate ? " · " + new Date(assignment.dueDate * 1000).toLocaleDateString("es-ES") : "";
      option.textContent = assignment.course + " — " + assignment.name + due;
      select.append(option);
    }
    select.disabled = moodleAssignments.length === 0;
    byId("agent-generate-all").disabled = moodleAssignments.length === 0;
    byId("moodle-assignment-info").textContent = "Se han cargado " + moodleAssignments.length + " actividades, ordenadas por fecha de entrega.";
    await refreshSavedDrafts();
  } catch (error) {
    byId("moodle-message").textContent = error.message;
    byId("agent-generate-all").disabled = true;
  } finally { byId("moodle-load").disabled = !moodleAssignments.length; }
}

function showDraft(content) {
  lastDraft = content;
  byId("agent-output").textContent = content;
  byId("agent-copy").disabled = false;
  byId("agent-download").disabled = false;
}

async function saveDraft(name, content) {
  await apiRequest("/api/agent/drafts", { method: "POST", body: JSON.stringify({ name, content }) });
  await refreshSavedDrafts();
}

async function refreshSavedDrafts() {
  const list = byId("agent-saved-drafts");
  if (!list) return;
  try {
    const result = await apiRequest("/api/agent/drafts");
    list.replaceChildren();
    const drafts = result.drafts || [];
    if (!drafts.length) {
      const empty = document.createElement("span");
      empty.className = "fine-print";
      empty.textContent = "Todavía no hay borradores guardados.";
      list.append(empty);
      return;
    }
    for (const draft of drafts.slice(0, 30)) {
      const button = document.createElement("button");
      button.type = "button";
      button.className = "saved-draft-button";
      const idMatch = draft.name.match(/^draft-([0-9]+)\.md$/);
      const assignment = idMatch ? moodleAssignments.find((item) => String(item.id) === idMatch[1]) : null;
      const label = assignment ? assignment.course + " — " + assignment.name : draft.name.replace(/^draft-/, "").replace(/\.md$/, "");
      button.textContent = label + " · " + Math.max(1, Math.round(draft.size / 1024)) + " KB";
      button.addEventListener("click", () => openSavedDraft(draft.name));
      list.append(button);
    }
  } catch (error) {
    list.textContent = "No se pudieron leer los borradores: " + error.message;
  }
}

async function openSavedDraft(name) {
  try {
    const result = await apiRequest("/api/agent/drafts/" + encodeURIComponent(name));
    showDraft(result.content);
    byId("moodle-assignment-info").textContent = "Borrador recuperado de la USB: " + result.name;
  } catch (error) { byId("moodle-message").textContent = error.message; }
}

function draftFileName(assignmentId) {
  return assignmentId ? "draft-" + String(assignmentId) + ".md" : "draft-manual-" + Date.now() + ".md";
}

byId("moodle-load").addEventListener("click", loadMoodleAssignments);
byId("moodle-disconnect").addEventListener("click", async () => {
  try {
    await apiRequest("/api/moodle/disconnect", { method: "POST", body: "{}" });
    moodleAssignments = [];
    byId("moodle-assignments").replaceChildren(new Option("Conecta Moodle para cargar actividades", ""));
    byId("moodle-assignments").disabled = true;
    byId("agent-generate-all").disabled = true;
    byId("moodle-assignment-info").textContent = "Todavía no hay ninguna actividad seleccionada.";
    setStatus("moodle-status", "Desconectado", "neutral");
    byId("moodle-disconnect").disabled = true;
    byId("moodle-load").disabled = true;
    byId("moodle-message").textContent = "Token eliminado de la memoria. Los borradores permanecen en la USB.";
  } catch (error) { byId("moodle-message").textContent = error.message; }
});
byId("moodle-assignments").addEventListener("change", () => {
  const assignment = moodleAssignments.find((item) => String(item.id) === byId("moodle-assignments").value);
  if (!assignment) { byId("moodle-assignment-info").textContent = "Todavía no hay ninguna actividad seleccionada."; return; }
  const due = assignment.dueDate ? new Date(assignment.dueDate * 1000).toLocaleString("es-ES") : "Sin fecha indicada";
  const attachments = assignment.attachments?.length ? "\nAdjuntos detectados: " + assignment.attachments.map((item) => item.name).join(", ") : "";
  byId("moodle-assignment-info").textContent = assignment.course + " · " + assignment.name + "\nEntrega: " + due + "\n\n" + assignment.intro.slice(0, 5000) + attachments;
});

byId("agent-generate").addEventListener("click", async () => {
  const task = byId("agent-task").value.trim();
  const assignmentId = byId("moodle-assignments").value;
  if (!task && !assignmentId) {
    byId("agent-output").textContent = "Selecciona una actividad de Moodle o pega el enunciado.";
    return;
  }
  byId("agent-generate").disabled = true;
  byId("agent-generate-all").disabled = true;
  byId("agent-output").textContent = "El modelo local está preparando el trabajo…";
  try {
    const result = await apiRequest("/api/agent/generate", {
      method: "POST",
      body: JSON.stringify({ task, assignmentId: assignmentId || undefined })
    });
    showDraft(result.answer);
    try {
      const filename = draftFileName(assignmentId);
      await saveDraft(filename, result.answer);
      byId("moodle-message").textContent = "Borrador guardado en la memoria USB: " + filename;
    } catch (saveError) {
      byId("moodle-message").textContent = "El borrador está visible, pero no se pudo guardar en la USB: " + saveError.message;
    }
    setStatus("llm-status", "Borrador generado · " + result.model, "good");
  } catch (error) {
    lastDraft = "";
    byId("agent-output").textContent = "No se pudo generar el trabajo.\n\n" + error.message;
    byId("agent-copy").disabled = true;
    byId("agent-download").disabled = true;
    await refreshLocalModelStatus();
  } finally {
    byId("agent-generate").disabled = false;
    byId("agent-generate-all").disabled = moodleAssignments.length === 0;
  }
});

let cancelBatchRequested = false;
byId("agent-generate-all").addEventListener("click", async () => {
  if (!moodleAssignments.length) return;
  cancelBatchRequested = false;
  const queue = moodleAssignments.slice();
  const succeeded = [];
  const failed = [];
  byId("agent-generate-all").disabled = true;
  byId("agent-generate").disabled = true;
  byId("agent-cancel-all").hidden = false;
  byId("agent-cancel-all").disabled = false;
  byId("agent-copy").disabled = true;
  byId("agent-download").disabled = true;
  byId("agent-output").textContent = "Preparando " + queue.length + " actividades, ordenadas por fecha de entrega…";
  for (let index = 0; index < queue.length; index += 1) {
    if (cancelBatchRequested) break;
    const assignment = queue[index];
    byId("agent-output").textContent = "Trabajando en " + (index + 1) + " de " + queue.length + ": " + assignment.course + " — " + assignment.name + "\nEl modelo está resolviendo la actividad. No cierres Trabajodor durante este proceso.";
    try {
      const result = await apiRequest("/api/agent/generate", {
        method: "POST",
        body: JSON.stringify({ task: "", assignmentId: String(assignment.id) })
      });
      const filename = draftFileName(assignment.id);
      await saveDraft(filename, result.answer);
      succeeded.push({ name: assignment.name, filename });
      setStatus("llm-status", "Preparadas " + succeeded.length + " de " + queue.length, "good");
    } catch (error) {
      failed.push({ name: assignment.name, error: error.message });
    }
  }
  const lines = [
    "Proceso terminado.",
    "Borradores guardados: " + succeeded.length,
    "No se pudieron preparar: " + failed.length,
    cancelBatchRequested ? "Cancelado por el usuario; la actividad en curso terminó antes de detenerse." : "",
    "",
    ...succeeded.map((item) => "✓ " + item.name + " → " + item.filename),
    ...failed.map((item) => "✗ " + item.name + " → " + item.error),
    "",
    "Los borradores están guardados en la USB. Ábrelos desde la lista para revisarlos."
  ].filter(Boolean);
  byId("agent-output").textContent = lines.join("\n");
  lastDraft = "";
  byId("agent-copy").disabled = true;
  byId("agent-download").disabled = true;
  byId("agent-generate").disabled = false;
  byId("agent-generate-all").disabled = moodleAssignments.length === 0;
  byId("agent-cancel-all").hidden = true;
  byId("agent-cancel-all").disabled = true;
  await refreshSavedDrafts();
  if (failed.length) byId("moodle-message").textContent = "Se guardaron " + succeeded.length + " borradores; " + failed.length + " actividades necesitan revisión.";
  else byId("moodle-message").textContent = "Todos los borradores listados por Moodle se guardaron en la USB. Revisa cada uno antes de usarlo.";
});
byId("agent-cancel-all").addEventListener("click", () => {
  cancelBatchRequested = true;
  byId("agent-cancel-all").disabled = true;
  byId("moodle-message").textContent = "El lote se cancelará al terminar la actividad actual.";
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
byId("agent-model").addEventListener("change", refreshLocalModelStatus);

refreshVmStatus();
refreshLocalModelStatus();
loadTasksFromUsb();

function addMessage(text, className) {
  const message = document.createElement("div");
  message.className = "message " + className;
  message.textContent = text;
  byId("chat-log").append(message);
  byId("chat-log").scrollTop = byId("chat-log").scrollHeight;
}
