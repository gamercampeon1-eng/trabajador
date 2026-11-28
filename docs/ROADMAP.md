# Trabajodor — hoja de ruta

## Estado actual
- Interfaz web estática con navegación, lista de tareas local y chat claramente marcado como demostración.
- El estado del ordenador virtual indica que no está conectado.
- No hay backend, autenticación, persistencia, ejecución de código ni proveedor remoto configurado.

## Etapas propuestas
1. Implementar el ordenador Linux local con QEMU + Debian XFCE + noVNC, con persistencia y acceso solo por loopback. Consultar [el diseño de la VM Linux local](LOCAL_LINUX_VM.md).
2. Completar el empaquetado USB y verificar rutas relativas, persistencia en la unidad y arranque sin red. Consultar [el diseño del modo portable](PORTABLE_MODE.md).
3. Validar la interfaz y las necesidades del espacio de trabajo.
4. Elegir un proveedor de entorno remoto y comprobar sus costes, límites y requisitos antes de crear recursos.
5. Diseñar autenticación y API; no guardar secretos en el navegador ni en el repositorio.
6. Implementar un entorno aislado por usuario, con límites de CPU/RAM/tiempo, cuotas, limpieza y auditoría.
7. Conectar archivos y tareas con almacenamiento seguro.
8. Probar un modelo local de Ollama en el PC y decidir si Trabajodor lo usará mediante un puente local autenticado o si el asistente vivirá en el servidor.
9. Añadir integración con robótica y asistente de IA solo después de definir permisos y límites.
10. Automatizar pruebas, despliegue y documentación.

## Principios de seguridad
- No ejecutar código arbitrario en el servidor web principal.
- No exponer terminales o puertos remotos directamente a Internet.
- No solicitar ni almacenar claves privadas en el frontend.
- No habilitar recursos con coste ni crear cuentas externas sin aprobación explícita.
- Mantener claramente separados el modo de demostración y las funciones conectadas.
