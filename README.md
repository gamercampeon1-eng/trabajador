# Trabajodor

Espacio de trabajo educativo portable para robótica, programación y ayuda con actividades de Moodle. Se desarrolla desde cero; no usa ni copia el proyecto ESLAVO anterior.

## Estado real del proyecto

La rama `main` ya contiene una primera implementación del runtime local:
- Servidor local HTTP/WebSocket restringido a `127.0.0.1`.
- Gestor QEMU para una máquina Debian persistente, mostrada en la interfaz mediante noVNC.
- Motor de IA `llama.cpp` para ejecutar Qwen3 4B Q4_K_M desde la memoria USB, sin instalar Ollama en el ordenador del aula.
- Conector de solo lectura para actividades Moodle y generador local de borradores.
- Preparadores de memoria USB para Windows y EducaAndOS.
- Pruebas automáticas de API, seguridad, saneado de actividades y estado del gestor VM.

**Importante:** el código y las pruebas automáticas están en el repositorio, pero todavía no se ha probado el arranque de QEMU, el escritorio Debian ni el modelo en un portátil real con EducaAndOS. No se debe considerar el ordenador Linux «instalado» hasta completar la preparación e instalación inicial indicada abajo.

## Compartirlo con amigos e instalarlo en una USB

El instalador sencillo es `INSTALAR_TRABAJODOR.bat`. Cada amigo debe descargar una copia del repositorio y ejecutarlo en Windows con la USB conectada. Este instalador prepara la USB para EducaAndOS; **no es una aplicación nativa de Windows**. No compartáis una USB con datos personales ni copiéis tokens de Moodle: cada persona debe conectar su propia cuenta y usar su propio almacenamiento.

La memoria USB debe estar en exFAT o NTFS (no FAT32) y tener al menos 12 GB libres. La preparación requiere Internet y puede tardar bastante por las descargas grandes.

1. Descarga el repositorio completo en la memoria USB.
2. En un PC Windows con Internet, ejecuta `INSTALAR_TRABAJODOR.bat` (o el preparador avanzado `PREPARAR_USB_WINDOWS.bat`).
3. El preparador descarga y verifica Node portable para Linux, llama.cpp, Qwen3 4B Q4_K_M, QEMU-AppImage y el DVD-1 de Debian. También instala en la USB las dependencias JavaScript de noVNC y WebSocket.
4. Deja que termine y expulsa la memoria de forma segura.

Las descargas verifican sus sumas SHA-256/SHA-512 antes de usarse. QEMU se obtiene de un empaquetado AppImage de la comunidad, no de un binario oficial del proyecto QEMU.

## Usarlo en el ordenador de clase (EducaAndOS)

El objetivo es no necesitar Ollama, instalaciones globales ni permisos de administrador. Los archivos grandes (modelo, ISO y disco virtual) permanecen en la USB. El preparador ahora crea su área temporal dentro de `data/` de la USB; el lanzador también dirige allí `TMPDIR` y la caché XDG para evitar llenar el disco interno del aula.

Esto minimiza la escritura en el PC, pero **no garantiza un consumo total de disco interno inferior a 8 GB**: EducaAndOS, el navegador y sus propios temporales siguen usando el almacenamiento del equipo. La aplicación no copia deliberadamente el modelo ni el disco virtual al PC. Se requiere que el sistema permita ejecutar desde USB; no se intenta eludir un bloqueo `noexec`.

1. Conecta la USB.
2. Abre una terminal en la carpeta de Trabajodor y ejecuta `bash PREPARAR_EDUCAANDOS.sh`. Este paso verifica la caché, extrae el runtime Linux en una carpeta temporal y deja los binarios listos en la USB.
3. Ejecuta `bash INICIAR_EDUCAANDOS.sh`.
4. Se abrirá Trabajodor en `http://127.0.0.1:4179`.

El lanzador comprueba `noexec` y la ejecución real desde la USB. Si el centro bloquea la ejecución desde unidades extraíbles, Trabajodor se detiene y no intenta eludir esa política. La primera preparación puede requerir Internet si la USB no se ha preparado previamente en Windows. El USB debe permanecer conectado mientras se usa Trabajodor; con una sola memoria, tú e Iván podréis usarlo por turnos, no simultáneamente.

## Instalar el ordenador Linux virtual

En Trabajodor abre **Ordenador Linux** y pulsa **Iniciar Linux**. En el primer arranque:
1. Completa el instalador Debian desde el DVD de la USB.
2. En la selección de software marca **XFCE** y las utilidades estándar del sistema.
3. Instala GRUB en el disco virtual y reinicia.
4. Cuando veas el escritorio Debian, pulsa **Ya instalé Debian** en Trabajodor.

El disco `data/linux-vm/debian.qcow2` tiene 32 GB virtuales y crece según se use; no reserva 32 GB de golpe. QEMU usa KVM cuando el usuario puede acceder a `/dev/kvm`; si no, usa emulación por software (TCG), que puede resultar lenta. El perfil del aula empieza con 2 GB de RAM y 2 vCPU para dejar recursos al modelo local. El Linux invitado no tiene red por defecto.

## IA local y Moodle

- El modelo predeterminado es Qwen3 4B Q4_K_M en CPU, almacenado en `data/models`. No requiere Ollama ni GPU dedicada, aunque el rendimiento depende del procesador y de la RAM disponibles.
- El chat y el ayudante inician automáticamente el motor local cuando lo necesitan.
- Moodle se conecta mediante HTTPS y un token de servicio web. El administrador del centro debe habilitar REST y permitir las funciones de consulta necesarias.
- Si Moodle no permite la API, puedes pegar el enunciado manualmente.
- La primera versión importa actividades tipo Tarea; los adjuntos se identifican por nombre, pero aún no se descargan ni analizan sus contenidos.
- El agente puede preparar una actividad o procesar en serie las tareas devueltas por Moodle, ordenadas por fecha de entrega. Cada borrador se guarda como Markdown en `data/moodle-drafts/` dentro de la USB. **No pulsa «Entregar», no envía actividades ni cambia calificaciones.** Revisa el resultado y realiza tú mismo la entrega.

## Seguridad y privacidad

- El servidor Trabajodor, VNC y llama.cpp escuchan solo en loopback.
- La conexión VNC usa un ticket efímero; el puerto VNC no se publica en la red del aula.
- La VM no tiene red por defecto y no monta discos ni carpetas completas del anfitrión.
- El token Moodle solo permanece en memoria mientras Trabajodor está abierto; no se guarda en la USB.
- No se guardan secretos ni claves en el repositorio.

## Pruebas y estado de validación

El workflow **Local runtime checks** valida sintaxis JavaScript/Bash y pruebas automáticas del servidor local en GitHub Actions. También analiza sintaxis del preparador PowerShell en un runner Windows. Eso no sustituye la validación física en EducaAndOS.

Pendiente de validar en un equipo real:
- Preparación Windows de una USB de 128 GB desde cero y segunda ejecución sin volver a descargar lo que ya está verificado.
- Arranque en EducaAndOS sin privilegios de administrador.
- Funcionamiento real de la AppImage QEMU y de llama.cpp en el equipo escolar.
- Instalación Debian XFCE, reinicio, persistencia y apagado normal.
- Rendimiento del escritorio con y sin KVM y velocidad del modelo Qwen3.
- Conexión a Moodle del centro (requiere URL y token autorizados).

Consulta [la hoja de ruta](docs/ROADMAP.md), [el diseño del modo USB](docs/PORTABLE_MODE.md), [la arquitectura Linux local](docs/LOCAL_LINUX_VM.md) y [el ayudante de Moodle](docs/MOODLE_AGENT.md).
