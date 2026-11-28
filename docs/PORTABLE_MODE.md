# Modo USB local — preparación para el aula

## Diseño actual

La ruta soportada para el aula es una USB de 128 GB preparada desde Windows y utilizada en un PC EducaAndOS x86_64. La carpeta contiene el runtime, el modelo local y los datos. No requiere Ollama, un servidor en la nube ni instalación global.

## Preparación en casa (Windows con Internet)

1. Usa una USB exFAT o NTFS; FAT32 no admite los archivos grandes. Reserva al menos 12 GB libres para los componentes iniciales.
2. Descarga el repositorio completo en la USB.
3. Ejecuta `PREPARAR_USB_WINDOWS.bat`. El script descarga Node.js, dependencias web, llama.cpp CPU x64, Qwen3 4B Q4_K_M, QEMU-AppImage y el DVD-1 de Debian.
4. Cada componente se valida mediante SHA-256 o SHA-512 antes de conservarse. Las descargas válidas se reutilizan en siguientes ejecuciones.

El preparador Windows solo escribe en la USB y en una carpeta temporal del sistema; no instala programas globales.

## Uso en el aula (EducaAndOS)

1. Conecta la USB.
2. Abre una terminal en la carpeta de Trabajodor.
3. Ejecuta `bash PREPARAR_EDUCAANDOS.sh`. Verifica la caché, extrae el runtime Linux en `/tmp`, copia el binario Node y prepara el disco qcow2.
4. Ejecuta `bash INICIAR_EDUCAANDOS.sh` y abre Trabajodor en `http://127.0.0.1:4179`.

El modo offline presupone que los recursos ya fueron precargados desde Windows. El preparador comprueba `noexec` y realiza una prueba real de ejecución desde la USB. Si el centro impide ejecutar binarios desde unidades extraíbles, se detiene sin buscar formas de eludir la política.

## Componentes y huella

- Node portable + librerías web: unas decenas de MB.
- Qwen3 4B Q4_K_M: aproximadamente 2,5 GB, modelo CPU sin Ollama.
- llama.cpp CPU x64: unas decenas de MB.
- QEMU-AppImage comunitaria: alrededor de 170 MB según la release descargada.
- Debian DVD-1: varios GB, con suma oficial SHA-512.
- Disco Debian: 32 GB virtuales dinámicos; el archivo real crece con el uso.

Una USB de 128 GB dispone de espacio suficiente para el paquete inicial, el disco virtual y los proyectos. El rendimiento de E/S depende de la velocidad real de la memoria; un SSD externo o USB 3.x rápido es preferible.

## Seguridad y límites

- Servidor Trabajodor, VNC y llama.cpp escuchan en loopback.
- La VM no tiene red por defecto y no monta unidades ni carpetas completas del anfitrión.
- El token Moodle no se persiste.
- No se solicita administrador, no se usa `sudo`, no se deshabilita antivirus y no se cambian políticas del centro.
- TCG es emulación por software; sin KVM la máquina puede ir lenta.
- No se garantiza que cada versión de EducaAndOS tenga las bibliotecas necesarias para los binarios portables. Se debe probar en el equipo real del centro.

## Validación pendiente

La sintaxis Bash/JavaScript y las pruebas automáticas del runtime se comprueban en CI. Aún falta una prueba de campo de una USB física de 128 GB en un portátil real EducaAndOS, instalación Debian XFCE, encendido/apagado y mediciones de velocidad de Qwen3.
