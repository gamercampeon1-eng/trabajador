const byId = (id) => document.getElementById(id);
const TASKS_KEY = "trabajodor.tasks.v1";

const views = {
  workspace: ["Mi espacio", "¿Qué vamos a construir hoy?"],
  tasks: ["Tareas", "Organiza el siguiente paso."],
  files: ["Archivos", "Los archivos todavía no están conectados."],
  robotics: ["Robótica", "Prepara aquí tus proyectos y prácticas."],
  computer: ["Ordenador virtual", "Consulta el estado de tu entorno remoto."]
};

document.querySelectorAll("[data-view]").forEach((button) => {
  button.addEventListener("click", () => {
    const view = button.dataset.view;
    document.querySelectorAll(".nav-item").forEach((item) => item.classList.toggle("active", item.dataset.view === view));
    byId("crumb-current").textContent = views[view][0];
    byId("page-title").textContent = views[view][1];
    if (view === "computer") byId("status-dialog").showModal();
  });
});

byId("status-details").addEventListener("click", () => byId("status-dialog").showModal());
byId("close-dialog").addEventListener("click", () => byId("status-dialog").close());

byId("add-task").addEventListener("click", () => {
  const form = byId("task-form");
  form.hidden = !form.hidden;
  if (!form.hidden) byId("task-input").focus();
});

function readTasks() {
  try {
    const parsed = JSON.parse(localStorage.getItem(TASKS_KEY) || "[]");
    return Array.isArray(parsed) ? parsed.filter((task) =>
      task && typeof task.title === "string" && typeof task.done === "boolean"
    ) : [];
  } catch {
    return [];
  }
}

function saveTasks(tasks) {
  try {
    localStorage.setItem(TASKS_KEY, JSON.stringify(tasks));
    return true;
  } catch {
    return false;
  }
}

let tasks = readTasks();
function renderTasks() {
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
  tasks.push({ title, done: false });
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
