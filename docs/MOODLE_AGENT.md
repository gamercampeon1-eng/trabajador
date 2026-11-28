# Agente local de Moodle

## Qué hace esta primera integración
- Conecta con una instalación Moodle mediante su API oficial de servicios web (HTTPS y token de servicio).
- Consulta las actividades tipo tarea disponibles para el usuario conectado.
- Lee el enunciado y prepara un borrador en español con el modelo local de Ollama (por defecto, `qwen3:8b`).
- También permite pegar manualmente el enunciado si el centro no tiene activada la API.
- El token de Moodle solo vive en memoria mientras el servicio local está abierto; no se guarda en archivos ni en el navegador.
- El modelo y las respuestas se procesan en el PC mediante Ollama.

## Requisitos
1. Moodle debe tener habilitados los servicios web REST y el administrador debe permitir las funciones `core_webservice_get_site_info` y `mod_assign_get_assignments` en el servicio asignado al usuario.
2. La dirección del sitio debe ser HTTPS.
3. Ollama debe estar ejecutándose en el mismo PC y tener descargado `qwen3:8b` (o configurar `OLLAMA_MODEL`).
4. La primera llamada puede tardar mientras el modelo carga en memoria.

Moodle documenta `mod_assign_get_assignments` como función de consulta de cursos y tareas. No todos los centros habilitan REST o las funciones del servicio móvil; si no está disponible, utiliza el modo de pegar el enunciado.

## Automatización y límites
- El agente prepara, ordena y revisa respuestas; puede explicar cada paso y guardar el borrador localmente.
- Esta versión no envía tareas, no pulsa «Entregar», no cambia calificaciones ni modifica cursos.
- El estudiante debe revisar el resultado y realizar personalmente la entrega en Moodle. Las normas del centro y del profesor siguen siendo aplicables.
- No se piden ni se almacenan contraseñas de Moodle. Se utiliza un token de servicio web introducido voluntariamente, solo en memoria.
