# Trabajodor

Trabajodor es un espacio de trabajo web para tareas de robótica y programación educativa. Se desarrolla desde cero; no se copia código del proyecto ESLAVO anterior.

## Estado actual: prototipo web

La primera interfaz ya está en el repositorio. Incluye navegación, lista de tareas guardada en el almacenamiento local del navegador y un chat de demostración. La lista de tareas permanece en el mismo navegador y perfil; no se sincroniza con otros dispositivos.

**Todavía no hay** backend, inicio de sesión, ordenador remoto, ejecución de programas ni conexión a un modelo de IA. La pantalla indica explícitamente ese estado.

## Probar la interfaz

Abre `index.html` en un navegador moderno. No necesita instalar dependencias ni ejecutar un servidor para probar la interfaz estática. También puede servirse con cualquier servidor estático.

## Objetivo del proyecto
- Acceso desde el navegador, sin instalar programas en el ordenador del usuario.
- Herramientas orientadas a robótica y programación educativa.
- Separación entre interfaz, API y ejecución remota.
- Seguridad: secretos solo en variables de entorno, autenticación, límites de recursos y aislamiento de sesiones.
- Documentación y pruebas desde el primer incremento.

## Principios
1. No afirmar que existe un ordenador remoto hasta que haya un proveedor y un entorno desplegado y probado.
2. No incluir claves, tokens, contraseñas ni datos personales en el repositorio.
3. No ejecutar código arbitrario en el servidor web principal; usar entornos aislados y con límites.
4. Priorizar una primera versión pequeña que se pueda ejecutar y verificar antes de añadir funciones.
5. Mantener el repositorio anterior intacto, sin copiar sus archivos.

## Siguientes etapas
1. Validar la interfaz y las necesidades del espacio de trabajo.
2. Elegir un proveedor remoto y comprobar costes y límites antes de crear recursos.
3. Diseñar autenticación y API; no guardar secretos en el navegador ni en el repositorio.
4. Implementar un entorno aislado por usuario, con límites de recursos, cuotas, limpieza y auditoría.
5. Conectar archivos, herramientas educativas y, si se decide, un asistente de IA.
6. Añadir pruebas, despliegue y documentación.

Consulta [la hoja de ruta](docs/ROADMAP.md).

## Seguridad
Este repositorio es público. No publiques aquí secretos, claves API, contraseñas, archivos `.env` ni datos personales. Si necesitas privacidad, cambia la visibilidad desde Settings → General → Danger Zone → Change repository visibility.
