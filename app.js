const byId = (id) => document.getElementById(id);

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

byId("task-form").addEventListener("submit", (event) => {
  event.preventDefault();
  const input = byId("task-input");
  const title = input.value.trim();
  if (!title) return;
  const empty = byId("task-list").querySelector(".empty-state");
  if (empty) empty.remove();
  const item = document.createElement("li");
  item.className = "task-row";
  const checkbox = document.createElement("input");
  checkbox.type = "checkbox";
  checkbox.setAttribute("aria-label", "Marcar tarea como completada");
  const label = document.createElement("span");
  label.textContent = title;
  checkbox.addEventListener("change", () => item.classList.toggle("done", checkbox.checked));
  item.append(checkbox, label);
  byId("task-list").append(item);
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