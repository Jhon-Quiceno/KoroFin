# Comprobar proveedores y modelos de IA

El endpoint `/api/ai/providers/status` solo dice si hay una clave configurada, **no** si el modelo
responde. Los modelos gratuitos se retiran con frecuencia (404/410), así que existe
`tool/ai/check_providers.py`: reproduce las llamadas de `AiChatClient` con una petición mínima
(chat y, si hay modelo de visión, una imagen diminuta) y consulta `GET /models` de cada proveedor
para sugerir reemplazos.

## Cómo correrla

```
python tool/ai/check_providers.py                 # todos los proveedores con clave
python tool/ai/check_providers.py --solo groq     # uno solo
python tool/ai/check_providers.py --timeout 60 --json
```

Solo usa la biblioteca estándar de Python. Lee las variables del entorno y, si existen, de
`korofin-backend/.env` y `.env` (el entorno gana). Nunca imprime claves (a lo sumo los últimos 4
caracteres enmascarados) ni cuerpos de respuesta completos (máx. 200 caracteres, filtrados).
Hace llamadas reales: consumen una cantidad mínima de cuota.

## Cómo leer el resultado

La tabla trae proveedor, modelo, tipo (chat/visión), estado, latencia y recomendación.

| Estado | Significado |
|---|---|
| `OK` | El modelo respondió |
| `401/403 clave inválida o sin permiso` | Revisar `<PROVEEDOR>_API_KEY` |
| `404/410 modelo inexistente o retirado` | Cambiar el modelo (se listan 2-3 alternativas vigentes) |
| `429 cuota/límite` | Esperar o usar otro proveedor |
| `5xx proveedor caído`, `timeout` | Suele ser temporal: reintentar |

El resumen final indica qué proveedores sirven hoy para chat y visión, cuál es el primero según la
prioridad efectiva (`AI_PROVIDER_PRIORITY`, o `AI_TASK_PRIORITY_STATEMENT_EXTRACT` para visión) y
las variables a cambiar. Código de salida: `0` si al menos un proveedor sirve para chat, `1` si
ninguno (o si no hay claves).

## Cambiar un modelo o una clave

Variables: `GEMINI_`, `NVIDIA_`, `OPENROUTER_`, `GROQ_`, `OPENCODE_` + `API_KEY` / `MODEL`, y
`VISION_MODEL` solo en Gemini, NVIDIA y OpenRouter.

- **Render:** servicio -> *Environment* -> editar o agregar la variable -> guardar (redespliega).
- **Local:** editar `korofin-backend/.env` y reiniciar el backend.

Si no se fija un modelo, el backend usa el default de `SupportedAiProvider.java`; la herramienta
mantiene una copia de ese catálogo, así que si cambias los defaults allí, actualiza `CATALOGO` en
`tool/ai/check_providers.py`.

Pruebas (sin red ni claves): `python -m unittest tool/ai/test_check_providers.py`
