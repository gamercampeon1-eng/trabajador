# Ayudante local de Moodle

## IA portable

El ayudante utiliza llama.cpp y Qwen3 4B Q4_K_M desde la memoria USB. No necesita Ollama instalado en el ordenador del aula. El motor y el archivo GGUF quedan dentro de `tools/` y `data/models/`; se ejecutan solamente en `127.0.0.1`.

La preparación está en `PREPARAR_USB_WINDOWS.bat` en casa y `PREPARAR_EDUCAANDOS.sh` en el aula. Se verifican las sumas SHA-256 del motor/modelo. El modelo ocupa aproximadamente 2,5 GB y genera en CPU, sin requerir GPU dedicada.

## Conexión Moodle

- Utiliza la API oficial de servicios web REST sobre HTTPS.
- El administrador de Moodle debe habilitar REST y permitir `core_webservice_get_site_info` y `mod_assign_get_assignments` en el servicio asignado.
- El usuario introduce la URL del sitio y un token de servicio web. El token se transmite por HTTPS en el cuerpo POST y solo permanece en la memoria del proceso; no se escribe en la USB ni en el navegador.
- La primera versión importa actividades del módulo Tarea. Si el centro no permite la API, se puede pegar el enunciado manualmente.
- Los adjuntos se identifican por nombre, pero todavía no se descargan ni se analizan.

## Preparación automática de actividades

1. Conecta Moodle cuando la API esté disponible.
2. Trabajodor lista las tareas devueltas por Moodle y las ordena por fecha de entrega.
3. Puedes preparar una actividad individual o pulsar **Preparar todas las tareas**.
4. El agente trabaja una por una, muestra el progreso, permite cancelar el lote después de la actividad en curso y guarda cada resultado como un archivo Markdown en `data/moodle-drafts/` de la USB.
5. Los borradores permanecen en la memoria USB al cerrar Trabajodor y se pueden volver a abrir, copiar o descargar.

Si el centro no permite la API, pega el enunciado manualmente. Los archivos adjuntos todavía requieren que el contenido se copie al enunciado o se añada manualmente.

## Límites deliberados

- La lista incluye las actividades que devuelve el servicio Moodle permitido; no se garantiza que incluya tareas de cursos o módulos que el centro no expone.
- No pulsa «Entregar», no envía actividades ni cambia calificaciones o cursos.
- No intenta eludir controles del centro, CAPTCHA, autenticación ni políticas de Moodle.
- No pide la contraseña de Moodle. El token de servicio web es introducido voluntariamente por el usuario y se mantiene solo en memoria.
- Una respuesta de IA puede equivocarse: verifica resultados, fuentes y requisitos de cada actividad antes de usarla.
