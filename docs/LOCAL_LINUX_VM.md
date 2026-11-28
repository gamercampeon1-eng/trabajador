# Ordenador Linux virtual local

## Decisión técnica

La vía principal para disponer de un Linux real, con escritorio gráfico y persistencia, es **QEMU en Windows + Debian con XFCE + noVNC**. QEMU ejecuta la máquina virtual en el propio PC; noVNC presenta su pantalla en una pestaña del navegador. La conexión se mantiene en loopback: solo el PC que ejecuta Trabajodor puede acceder por defecto.

No se usará v86 como motor principal del ordenador de escritorio. v86 resulta útil para demostraciones x86 ligeras en el navegador, pero el objetivo aquí es una máquina Linux persistente con un escritorio real. Tampoco se confundirá el ejecutor Docker de scripts con una VM.

## Topología

```
Trabajodor (navegador)
       | HTTP + WebSocket, solo 127.0.0.1
       v
Lanzador/servicio local de Trabajodor
       | supervisa inicio, estado, apagado y puertos
       +------ QEMU (VM Linux, disco qcow2 persistente)
       |             |
       |             +--- VNC, enlazado a loopback
       |
       +------ proxy WebSocket local (websockify)
                     |
                     +--- noVNC en la interfaz web
```

## Perfil inicial recomendado

- Invitado: Debian estable con escritorio XFCE, por ser más ligero que GNOME/KDE y adecuado para tareas educativas.
- CPU: 2 núcleos virtuales por defecto; permitir 4 si el anfitrión tiene recursos libres.
- RAM: 3 GB por defecto; opción de 4 GB si el PC anfitrión tiene al menos 16 GB.
- Disco: imagen qcow2 dinámica de 24 GB, almacenada en `data/linux-vm/` y creciendo según necesidad.
- Red: desactivada por defecto. Añadir modo NAT opcional y explícito si el usuario necesita instalar paquetes; nunca red en puente por defecto.
- Compartición: solo carpeta de proyectos dedicada, nunca todo el disco del anfitrión.
- Persistencia: disco virtual y configuración en la carpeta de datos portable.

Estos valores son un perfil inicial configurable, no una prueba de rendimiento ni una garantía para cualquier PC.

## Aceleración y compatibilidad Windows

QEMU puede usar WHPX para aceleración por hardware en Windows. Requiere que esté habilitada la característica Windows Hypervisor Platform y que la virtualización de CPU esté disponible. Si WHPX no está disponible, el lanzador debe informar claramente de ello. El modo de emulación por software puede ser mucho más lento y no debe presentarse como equivalente.

No se habilitarán características de Windows, no se pedirán permisos de administrador y no se cambiará la BIOS automáticamente. La app solo detectará requisitos y mostrará instrucciones.

## Seguridad obligatoria

- El panel web local, el servidor HTTP, el VNC y el proxy WebSocket solo escuchan en `127.0.0.1`; nunca en `0.0.0.0`.
- El puerto VNC no se expone directamente al navegador ni a la red local.
- El servicio local valida el origen, limita tamaño de mensajes y usa token efímero para la sesión WebSocket.
- No exponer QEMU monitor/QMP por TCP. Si se necesita control, usar un socket local protegido y gestionado por el lanzador.
- No montar carpetas del sistema, perfiles de navegador, claves, credenciales ni el disco C completo.
- No usar modo privilegiado, no elevar procesos y no ejecutar scripts recibidos por la API en el host.
- El apagado normal solicita al invitado cerrar; la terminación forzada queda como último recurso y se advierte que puede perder datos.
- Se debe comprobar que la imagen del sistema invitado y sus descargas tienen licencias y sumas de verificación publicadas.

## Experiencia en Trabajodor

La pantalla de Ordenador virtual debe mostrar:
- Estado real: no instalado, listo, iniciando, ejecutándose, detenido o error.
- Acciones: Preparar entorno, Iniciar, Abrir escritorio, Apagar y Reiniciar.
- Recursos asignados y espacio libre del disco virtual.
- Avisos de aceleración, almacenamiento insuficiente y apagado inesperado.
- Una terminal/visor gráfico integrado mediante noVNC y botón de pantalla completa.

No mostrar estado «Conectado» hasta completar una comprobación real del proceso QEMU, del WebSocket y de la pantalla.

## Portabilidad USB

La carpeta USB puede contener los binarios portables de QEMU, el cliente noVNC, el proxy local, el lanzador y el disco virtual. El disco virtual puede ocupar varios GB y necesita espacio libre real. Una memoria USB lenta empeorará el arranque y el rendimiento; se recomienda SSD externo o USB 3.x de alta velocidad para la VM.

El modo portable no garantiza que funcione en todos los ordenadores: algunos equipos bloquean ejecutables desde USB, tienen virtualización deshabilitada o carecen de WHPX. En esos casos se ofrecerá el modo web estático, sin fingir que el Linux está activo.

## Fases de implementación y aceptación

1. Detector local de arquitectura, virtualización disponible, WHPX y espacio libre.
2. Lanzador con arranque/parada segura de QEMU, puerto local efímero y logs sin secretos.
3. Integración de noVNC + proxy WebSocket local con validación de origen y token efímero.
4. Asistente de preparación que descarga una imagen Linux verificada solo con consentimiento y comprueba su checksum.
5. Crear disco persistente qcow2, arrancar Debian XFCE y verificar escritorio, teclado, ratón, reinicio y persistencia.
6. Compartir solo carpeta de proyectos, con límites y documentación.
7. Empaquetar para USB y probar en un Windows limpio con y sin WHPX.

No se declarará completado hasta probar un arranque real de QEMU con escritorio Linux, persistencia tras reiniciar y ausencia de puertos accesibles desde la LAN.
