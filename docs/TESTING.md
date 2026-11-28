# Comprobaciones manuales

Esta lista sirve para revisar el prototipo en un navegador sin instalar herramientas adicionales. Todavía no hay pruebas automatizadas ni un entorno de CI configurado.

## Arranque

1. Abre `index.html` directamente en un navegador moderno.
2. Comprueba que se carga la interfaz sin errores visibles.
3. Comprueba que el estado indica que el entorno remoto no está conectado.

## Navegación

- [ ] «Mi espacio» vuelve al inicio.
- [ ] «Tareas» desplaza la vista hasta la lista y enfoca el botón «Añadir».
- [ ] Los accesos rápidos actualizan el encabezado y llevan a la sección correspondiente.
- [ ] «Archivos» y «Robótica» muestran claramente que aún no están disponibles.
- [ ] «Ordenador virtual» explica que no hay servidor configurado.
- [ ] Los diálogos se pueden cerrar con su botón.

## Tareas locales

- [ ] Añadir una tarea vacía no crea una fila.
- [ ] Añadir una tarea válida la muestra en la lista.
- [ ] Marcarla como completada cambia su presentación y actualiza el contador pendiente/completada.
- [ ] El contador usa singular y plural correctamente.
- [ ] Quitarla la elimina.
- [ ] «Limpiar completadas» aparece solo si hay tareas completadas y las elimina sin tocar las pendientes.
- [ ] Recargar la página conserva las tareas en el almacenamiento local del navegador.

## Chat de demostración

- [ ] Enviar un mensaje lo muestra en el historial.
- [ ] La respuesta deja claro que no hay IA conectada y que el mensaje no se envió a un servidor.

## Límites actuales

- No hay cuenta, autenticación, backend ni sincronización.
- No hay máquina remota, ejecución de código ni simulador.
- Las tareas se guardan únicamente en el navegador actual.
- No se ha realizado todavía una ejecución automatizada de esta lista.
