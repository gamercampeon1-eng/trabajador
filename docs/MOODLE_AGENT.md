# Ayudante local de Moodle

## IA portable

El ayudante utiliza llama.cpp y el modelo Qwen3 4B Q4_K_M desde la memoria USB. No necesita Ollama instalado en el ordenador del aula. El motor y el archivo GGUF quedan dentro de `tools/` y `data/models/`; se ejecutan solamente en `127.0.0.1`.

La preparación está en `PREPARAR_EDUCAANDOS.sh`. Verifica las sumas SHA-256 de los binarios y del modelo. El modelo ocupa aproximadamente 2,5 GB. La generación se hace en CPU para funcionar sin GPU dedicada.

## Conexión Moodle

- Utiliza la API oficial de servicios web REST sobre HTTPS.
- El administrador de Moodle debe habilitar REST y permitir `core_webservice_get_site_info` y `mod_assign_get_assignments` en el servicio asignado.
- El usuario introduce la URL del sitio y un token de servicio web. El token se transmite por HTTPS en el cuerpo POST y solo permanece en la memoria del proceso; no se escribe en la USB ni en el navegador.
- La primera versión importa actividades del módulo Tarea. Si el centro no permite la API, se puede pegar el enunciado manualmente.
- Los adjuntos se identifican, pero todavía no se descargan ni se analizan todos sus formatos.

## Flujo de trabajo

1. Conecta Moodle cuando la API esté disponible.
2. Trabajodor lista las tareas devueltas por Moodle.
3. Selecciona una actividad o pega el enunciado.
4. El agente usa el modelo local y prepara un borrador en español, paso a paso.
5. Puedes copiarlo o descargarlo como Markdown, revisarlo y comprenderlo antes de usarlo.

## Límites deliberados

- No pulsa «Entregar», no envía actividades ni cambia calificaciones o cursos.
- No intenta eludir controles del centro, CAPTCHA, autenticación ni políticas de Moodle.
- No pide la contraseña de Moodle. El token de servicio web es introducido voluntariamente por el usuario.
- La disponibilidad de REST y los permisos dependen del centro; no todos los Moodle permiten esta integración.
- Una respuesta de IA puede equivocarse: verifica resultados, fuentes y requisitos de la actividad.
