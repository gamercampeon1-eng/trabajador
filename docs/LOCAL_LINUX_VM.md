# Ordenador Linux y modelo local en memoria USB

## Objetivo del modo de aula

Trabajodor está preparado para el escenario principal de un portátil de aula con EducaAndOS x86_64, sin Ollama y sin permisos de administrador. Los binarios, el modelo, la ISO y los proyectos viven dentro de la memoria USB de 128 GB.

## Preparación

1. Formatea la USB como exFAT, NTFS o ext4. FAT32 no sirve: no admite archivos individuales de más de 4 GB. Se necesitan al menos 12 GB libres para los componentes iniciales; el disco virtual puede crecer según el uso.
2. En un equipo con Internet, conecta la USB y ejecuta `bash PREPARAR_EDUCAANDOS.sh`. Descarga Node.js LTS, dependencias locales, el motor CPU de llama.cpp, Qwen3 4B GGUF, QEMU portable si el sistema no tiene QEMU, y el DVD-1 de Debian.
3. Los archivos descargados se verifican con SHA-256 o SHA-512 antes de usarse. El paquete QEMU-AppImage es un empaquetado comunitario, no una publicación oficial del proyecto QEMU.
4. En clase ejecuta `bash INICIAR_EDUCAANDOS.sh`. Se abre Trabajodor en `http://127.0.0.1:4179`.

No hace falta Ollama. La IA funciona desde la USB con llama.cpp y Qwen3 4B en formato Q4_K_M (aproximadamente 2,5 GB). El modelo se inicia automáticamente cuando se utiliza el chat o el ayudante de Moodle. Se ejecuta en CPU para mantener compatibilidad con los ordenadores escolares; no se presupone que tengan GPU dedicada.

## Máquina virtual Linux real

- Hipervisor: QEMU.
- Sistema invitado: Debian estable x86_64, instalado desde DVD-1.
- Escritorio: durante la instalación selecciona XFCE y las utilidades estándar del sistema.
- Disco: `data/linux-vm/debian.qcow2`, formato qcow2 de 32 GB virtuales y crecimiento dinámico.
- Memoria/CPU: perfil adaptado al host, configurable mediante `TRABAJODOR_VM_RAM_MB` y `TRABAJODOR_VM_CPUS`.
- Aceleración: KVM cuando el usuario puede abrir `/dev/kvm`; si no, QEMU usa TCG por software. TCG puede ser demasiado lento para trabajar con escritorio en algunos equipos.
- Pantalla: VNC local dentro de QEMU, mostrado en Trabajodor mediante noVNC y un WebSocket con ticket efímero.

En el instalador de Debian puedes seleccionar el entorno XFCE. Como se usa el DVD-1, la instalación no tiene que depender de una descarga de paquetes desde Internet. Al acabar, deja que la máquina reinicie desde el disco y pulsa «Ya instalé Debian» cuando veas el escritorio.

## Recursos y compatibilidad

- El modelo Qwen3 4B Q4_K_M ocupa unos 2,5 GB en disco; además necesita RAM para contexto e inferencia.
- La VM reserva inicialmente alrededor de 3 GB de RAM y 2 vCPU en el lanzador de EducaAndOS. El servicio local y la IA comparten la memoria del portátil.
- Si no hay KVM accesible, el escritorio emulado puede responder lentamente.
- Una memoria USB lenta perjudica el arranque y el guardado. Un SSD externo USB 3.x es preferible.
- El modo portable necesita que EducaAndOS permita ejecutar programas desde la USB. Si el montaje tiene `noexec` o las políticas del centro bloquean binarios, Trabajodor lo indicará y no intentará saltarse esa protección.
- No se cambia el sistema anfitrión, no se usa `sudo` y no se modifica la configuración de red de EducaAndOS.

## Seguridad local

- El servidor Trabajodor y sus endpoints solo escuchan en `127.0.0.1`, no en la red del aula.
- VNC y llama.cpp escuchan únicamente en loopback.
- El WebSocket de la pantalla usa un ticket aleatorio, de un solo uso y con caducidad breve.
- La VM no se ejecuta en modo `--privileged`; no se monta el disco del anfitrión ni carpetas personales del sistema.
- La contraseña del usuario Debian se crea dentro del instalador y no se almacena en Trabajodor.
- Las sesiones Moodle se desconectan al cerrar Trabajodor y el token no se guarda en la USB.

## Ayudante de Moodle

- Necesita que el centro permita los servicios web REST de Moodle y habilite `core_webservice_get_site_info` y `mod_assign_get_assignments`.
- Se conecta con la URL HTTPS del sitio y un token de servicio web que proporciona Moodle/administración del centro.
- Lee las actividades tipo tarea disponibles y utiliza el enunciado para preparar un borrador local.
- Si el servicio no está habilitado, puedes pegar manualmente el enunciado.
- No accede a todas las actividades de Moodle ni descarga aún todos los formatos de adjuntos.
- No pulsa «Entregar», no envía respuestas ni cambia calificaciones. Revisa y comprende el borrador y realiza tú mismo la entrega.

## Comprobaciones antes de llamarlo listo

- Preparación desde cero en una USB real de 128 GB con filesystem exFAT/NTFS/ext4.
- Arranque real en EducaAndOS x86_64 sin permisos de administrador.
- Prueba de inicio de Qwen3 local, chat y generación de un borrador sin Ollama.
- Instalación real de Debian XFCE desde el DVD-1.
- Reinicio de la VM, persistencia de archivos y apagado normal.
- Pruebas con KVM disponible y no disponible, así como con USB `noexec`.
- Verificación de que ningún puerto de VNC/llama.cpp/Trabajodor escucha en la LAN.
