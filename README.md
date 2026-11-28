# Trabajodor

Trabajodor es un proyecto nuevo para crear un espacio de trabajo de robótica accesible desde el navegador, con un ordenador de trabajo remoto y herramientas web. Se desarrolla desde cero; no se copia código del proyecto ESLAVO anterior.

## Objetivo inicial
- Interfaz web sencilla, clara y adaptable a ordenador.
- Acceso a un entorno remoto desde el navegador, sin instalar programas en el ordenador del usuario.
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

## Fases propuestas
1. Acordar arquitectura y límites de coste.
2. Crear una interfaz mínima y una API con pruebas.
3. Conectar un entorno remoto aislado para tareas autorizadas.
4. Añadir herramientas educativas y mejorar la experiencia de usuario.
5. Desplegar y documentar el proceso de uso.

## Estado
Inicio del proyecto. Todavía no hay un entorno remoto desplegado ni funciones de producción.

## Seguridad
Este repositorio es actualmente público. No publiques aquí secretos, claves API, contraseñas, archivos .env ni datos personales. Si se necesita privacidad, cambia la visibilidad desde Settings → General → Danger Zone → Change repository visibility.