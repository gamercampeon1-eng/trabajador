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
  computer: ["Ordenador virtual", "Consulta el estado de tu entorno remoto."]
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

    if (view === "workspace") {
      document.querySelector(".welcome").scrollIntoView({ behavior: "smooth", block: "start" });
    } else if (view === "tasks") {
      byId("task-panel").scrollIntoView({ behavior: "smooth", block: "center" });
      byId("add-task").focus({ preventScroll: true });
    } else if (view === "computer") {
      openStatusDialog("Estado del entorno", "El ordenador remoto no está configurado. No se ejecutan programas ni comandos desde esta página.");
    } else if (unavailableViews[view]) {
      openStatusDialog(unavailableViews[view].title, unavailableViews[view].body);
    }
  });
});

byId("status-details").addEventListener("click", () => {
  openStatusDialog("Estado del entorno", "El ordenador remoto no está configurado. No se ejecutan programas ni comandos desde esta página.");
});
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

function addMessage(text, className) {
  const message = document.createElement("div");
  message.className = "message " + className;
  message.textContent = text;
  byId("chat-log").append(message);
  byId("chat-log").scrollTop = byId("chat-log").scrollHeight;
}
