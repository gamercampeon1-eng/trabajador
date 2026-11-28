# Trabajodor — hoja de ruta

## Estado actual
- Interfaz web estática con navegación, lista de tareas local y chat claramente marcado como demostración.
- El estado del ordenador virtual indica que no está conectado.
- No hay backend, autenticación, persistencia, ejecución de código ni proveedor remoto configurado.

## Etapas propuestas
1. Validar la interfaz y las necesidades del espacio de trabajo.
2. Elegir un proveedor de entorno remoto y comprobar sus costes, límites y requisitos antes de crear recursos.
3. Diseñar autenticación y API; no guardar secretos en el navegador ni en el repositorio.
4. Implementar un entorno aislado por usuario, con límites de CPU/RAM/tiempo, cuotas, limpieza y auditoría.
5. Conectar archivos y tareas con almacenamiento seguro.
6. Probar un modelo local de Ollama en el PC y decidir si Trabajodor lo usará mediante un puente local autenticado o si el asistente vivirá en el servidor.
7. Añadir integración con robótica y asistente de IA solo después de definir permisos y límites.
8. Automatizar pruebas, despliegue y documentación.

## Principios de seguridad
- No ejecutar código arbitrario en el servidor web principal.
- No exponer terminales o puertos remotos directamente a Internet.
- No solicitar ni almacenar claves privadas en el frontend.
- No habilitar recursos con coste ni crear cuentas externas sin aprobación explícita.
- Mantener claramente separados el modo de demostración y las funciones conectadas.
