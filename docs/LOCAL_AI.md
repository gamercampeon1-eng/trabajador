# IA local para Trabajodor

## Recomendación inicial

El PC del proyecto se describió con una RTX 5070, 32 GB de RAM y Ollama ya instalado. Para empezar, probaría **Qwen2.5-Coder 14B** en Ollama como modelo de programación local. Es un salto de capacidad respecto al modelo Coder 7B ya instalado, pero en una GPU de 12 GB la cuantización y el contexto importan: empieza con contexto moderado y comprueba la memoria real. Si resulta demasiado lento o consume demasiada VRAM, conserva Qwen2.5-Coder 7B como alternativa rápida.

No es una garantía de rendimiento: la velocidad depende de la cuantización, el contexto, la versión de Ollama y la memoria que use Windows y otras aplicaciones. La recomendación debe confirmarse con una prueba en ese equipo.

## Instalación en el PC

En una terminal de Windows, con Ollama instalado:

```powershell
ollama pull qwen2.5-coder:14b
ollama run qwen2.5-coder:14b
```

Para comprobar qué modelos están disponibles:

```powershell
ollama list
```

No hace falta borrar los modelos existentes. Descargar este modelo ocupa espacio adicional en el disco.

## Cómo conectarlo a Trabajodor

Ollama expone una API local, normalmente en `http://localhost:11434`. La interfaz web no debe contener claves ni conectarse a una dirección pública de Ollama.

- **Interfaz local abierta en el mismo PC:** puede hablar con un pequeño servicio local que actúe como puente, con permisos y orígenes permitidos explícitamente.
- **Trabajodor alojado en la nube:** el servidor remoto no puede acceder directamente a `localhost` del PC del usuario. Haría falta un puente local autenticado o elegir un modelo ejecutado en el servidor.
- **Ordenador virtual remoto:** si el modelo debe ayudar dentro de esa máquina, habrá que instalar/ejecutar el modelo en el entorno remoto o diseñar una conexión segura con el PC. No se debe abrir el puerto 11434 a Internet.

## Prueba de conexión

Con Ollama ejecutándose, la API local permite listar modelos:

```powershell
Invoke-RestMethod http://localhost:11434/api/tags
```

Una respuesta correcta solo confirma que Ollama responde en ese PC; no significa que Trabajodor ya esté conectado.

## Seguridad

- No publicar el puerto local de Ollama ni desactivar el firewall para exponerlo.
- No enviar archivos o código privado a un proveedor externo sin consentimiento.
- Mantener la integración desactivada hasta definir autenticación, permisos y límites.
- No presentar el chat como conectado si no hay una respuesta real del modelo.

## Referencias

- [Biblioteca de modelos de Ollama](https://ollama.com/library)
- [Documentación de la API de Ollama](https://docs.ollama.com/api)
