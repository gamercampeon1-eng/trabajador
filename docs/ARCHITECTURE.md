# Arquitectura objetivo de Trabajodor

Este documento describe el diseño previsto; no significa que esos servicios estén desplegados.

## Componentes

1. **Frontend estático**: interfaz del navegador. No contiene credenciales de proveedores ni ejecuta código de usuario.
2. **API autenticada**: valida sesión, permisos, tamaño de solicitudes y cuotas. Es la única puerta de entrada a las funciones conectadas.
3. **Gestor de sesiones**: crea, consulta y termina sesiones de trabajo autorizadas. Comprueba límites antes de pedir recursos.
4. **Entorno aislado por sesión**: ejecuta herramientas dentro de un contenedor o sandbox efímero, sin privilegios, con límites de CPU, memoria, disco y tiempo.
5. **Almacenamiento**: guarda solo los datos necesarios y separa los archivos de cada usuario.

## Límites de seguridad

- Nunca exponer Docker socket, claves del proveedor ni puertos del entorno al navegador.
- No ejecutar comandos recibidos directamente por la API ni por el proceso web.
- Validar cada acción en el servidor; aplicar cuota y timeout.
- Separar la red de los entornos de ejecución y bloquear acceso a metadatos/servicios internos.
- Terminar sesiones inactivas y eliminar recursos temporales.
- Registrar eventos operativos sin guardar contraseñas, tokens ni contenido privado innecesario.
- Exigir autenticación antes de permitir crear sesiones o acceder a archivos.
- Mantener deshabilitada la ejecución remota hasta completar pruebas de aislamiento.

## API inicial propuesta

- `GET /api/health`: estado básico del servicio, sin revelar secretos.
- `GET /api/session`: sesión actual o estado desconectado.
- `POST /api/session`: solicitar una sesión; requiere autenticación y cuota.
- `DELETE /api/session/:id`: terminar únicamente la sesión del usuario autenticado.

La API debe devolver estado explícito cuando no exista proveedor configurado. No debe fingir una sesión activa.

## Decisiones pendientes

Antes de implementar el backend hay que elegir proveedor y comprobar precio, límites, región, persistencia, autenticación y política de uso. No se crea ningún recurso de pago sin aprobación explícita.
