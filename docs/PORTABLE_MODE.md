# Modo USB local — diseño y límites

## Objetivo
Que Trabajodor pueda llevarse en una memoria USB y abrirse en un PC Windows sin instalar dependencias. El modo USB debe funcionar sin Internet y sin servidor remoto. No debe modificar ni copiar código de ESLAVO.

## Lo que sí puede hacer el prototipo actual
- Abrir la interfaz estática desde `index.html`.
- Guardar tareas en el almacenamiento del navegador cuando ese navegador permita almacenamiento para archivos locales.
- Mostrar claramente que IA, ejecución de código y ordenador remoto no están conectados.

## Limitación importante
Abrir `index.html` desde una memoria USB no garantiza que los datos queden guardados en la memoria: los navegadores pueden aislar o limpiar el almacenamiento de archivos locales y los datos suelen quedar asociados al perfil del navegador. Tampoco convierte la memoria en un ordenador ni permite ejecutar código de forma segura.

## Diseño recomendado para la versión portable real
1. Empaquetar la interfaz y un runtime portable firmado/redistribuible en una carpeta USB, con rutas relativas y sin instalación global.
2. Añadir un lanzador Windows que compruebe requisitos, detecte la letra de unidad y abra la aplicación local. No debe elevar privilegios ni desactivar protecciones.
3. Guardar proyectos y ajustes explícitamente dentro de una carpeta `data/` de la USB, con exportación/importación y recuperación ante escrituras fallidas.
4. Mantener el modo sin conexión como predeterminado. No enviar telemetría ni contenido a servicios externos.
5. Mantener IA opcional: usar un runtime local ya instalado o permitir descargar un modelo conscientemente. No incluir modelos grandes por defecto; indicar espacio y compatibilidad antes de descargar.
6. No ofrecer ejecución arbitraria de programas desde la interfaz hasta contar con un sandbox aislado y límites. No ejecutar archivos de usuario mediante el proceso principal.
7. Si se usa un servidor local, enlazar solo a loopback, elegir un puerto libre, validar el origen y cerrar el proceso al salir. Nunca abrir el puerto a la red local o Internet por defecto.
8. En PCs de escuela, respetar las políticas: si bloquean ejecutables desde USB, ofrecer únicamente la interfaz web estática.

## Criterios de aceptación
- La carpeta se puede mover de una letra de unidad a otra sin romper rutas.
- No necesita permisos de administrador ni escribe fuera de la USB, salvo archivos temporales documentados.
- Los datos siguen presentes tras cerrar y volver a abrir; si la unidad está protegida contra escritura, se avisa sin perder silenciosamente cambios.
- Arranque sin red, mensajes de estado honestos y ninguna llamada de red inesperada.
- Pruebas en Windows con Chrome/Edge y con la USB retirada de forma segura.
- No se declara “portable completo” hasta probar persistencia real en la unidad y empaquetado en un PC limpio.

## Optimizaciones y revisión
- Mantener la interfaz ligera, sin frameworks ni dependencias de ejecución mientras siga siendo estática.
- Evitar operaciones de almacenamiento sin control de errores; mostrar al usuario si no se pudo guardar.
- Validar y limitar datos importados, y usar `textContent` para mostrar texto del usuario.
- Probar navegación por teclado, tamaños pequeños, almacenamiento bloqueado y datos corruptos.
- No prometer velocidad de IA sin medir el modelo y el equipo que lo ejecuta.
