# Trabajodor — hoja de ruta

## Estado actual

La rama `main` contiene una primera implementación del runtime local y de los preparadores USB:
- Servidor local loopback con cookie de sesión, controles de origen y WebSocket con ticket de un solo uso.
- Integración de QEMU y noVNC para una VM Debian persistente, sin red por defecto.
- Modelo Qwen3 4B Q4_K_M servido por llama.cpp en CPU, sin dependencia de Ollama.
- Integración de lectura de tareas Moodle (cuando el centro habilita REST) y generación local de borradores.
- Preparador Windows para descargar/verificar componentes y preparador EducaAndOS para completar la instalación.
- Workflow Linux de sintaxis y pruebas; workflow Windows para analizar la sintaxis de PowerShell.

**Estado de validación:** las pruebas automáticas de runtime pasaron en GitHub Actions en el commit `be73bd1`. La sintaxis del preparador Bash también se comprueba. Todavía no se ha probado la preparación completa de una USB física, el escritorio Debian en EducaAndOS ni el rendimiento de Qwen3 en un portátil escolar. No declarar la VM ni la IA como operativas en un aula hasta superar esas pruebas.

## Próximas fases

1. Ejecutar el preparador Windows en una USB exFAT/NTFS de 128 GB y comprobar que la segunda ejecución reutiliza las descargas verificadas.
2. Probar en EducaAndOS x86_64 con y sin KVM, confirmando que el centro permite ejecutar desde USB y midiendo memoria/CPU.
3. Completar la instalación inicial de Debian XFCE y verificar arranque, reinicio, apagado normal y persistencia del disco qcow2.
4. Probar llama.cpp/Qwen3 4B en CPU del equipo escolar; ajustar contexto, hilos y perfil de RAM con medidas reales.
5. Conectar una cuenta Moodle de prueba con un token limitado y comprobar las actividades permitidas por el centro.
6. Mejorar importación y análisis de adjuntos, formatos de tareas, rúbricas y guardado/exportación de borradores.
7. Añadir un perfil de escritorio más amplio, terminal y carpeta compartida de proyectos con límites explícitos.
8. Completar las pruebas de navegador y accesibilidad, empaquetado y documentación final.

## Límites deliberados

- No se crea infraestructura de nube ni recursos de pago.
- No se pide ni almacena la contraseña de Moodle.
- El agente prepara borradores y explicaciones; no pulsa «Entregar», no envía actividades ni cambia calificaciones.
- No se eluden `noexec`, restricciones del centro, autenticación ni controles de Moodle.
- No se expone VNC, llama.cpp ni el servicio local a la red del aula.
- El ordenador Linux local es una máquina virtual real solo cuando QEMU y el invitado se han instalado y comprobado; el panel no debe fingir que está encendida.
