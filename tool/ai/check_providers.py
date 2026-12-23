#!/usr/bin/env python3
"""Comprueba que proveedores y modelos de IA del backend de KoroFin siguen funcionando.

Reproduce las llamadas de `AiChatClient` (chat completions OpenAI-compatible) con una
peticion minima para el modelo de chat y, si hay modelo de vision, otra con una imagen
diminuta. Ademas consulta `GET /models` de cada proveedor para sugerir alternativas
vigentes cuando el modelo configurado ya no aparece.

Solo usa la biblioteca estandar. Nunca imprime claves ni cuerpos de respuesta completos.
Codigo de salida: 0 si al menos un proveedor sirve para chat, 1 si ninguno.

Uso: python tool/ai/check_providers.py [--solo gemini] [--timeout 30] [--json]
"""

import argparse
import base64
import json
import os
import re
import socket
import struct
import sys
import time
import urllib.error
import urllib.request
import zlib
from pathlib import Path

# --- Catalogo: espejo de SupportedAiProvider.java (mantener sincronizado) -------------------
# clave -> (base_url, modelo_chat_por_defecto, modelo_vision_por_defecto)
CATALOGO = {
    "nvidia": ("https://integrate.api.nvidia.com/v1",
               "meta/llama-3.2-11b-vision-instruct", "meta/llama-3.2-11b-vision-instruct"),
    "gemini": ("https://generativelanguage.googleapis.com/v1beta/openai",
               "gemini-3.5-flash", "gemini-3.5-flash"),
    "opencode": ("https://opencode.ai/inference/openai/v1", "deepseek-v4.1-flash-free", None),
    "openrouter": ("https://openrouter.ai/api/v1",
                   "nvidia/nemotron-3-nano-30b-a3b", "inclusionai/ling-3.0-flash-vl"),
    "groq": ("https://api.groq.com/openai/v1", "openai/gpt-oss-120b", "qwen/qwen3.8-27b"),
}
# Mismo orden que AiProviderRegistry.DEFAULT_PRIORITY.
PRIORIDAD_POR_DEFECTO = ["gemini", "nvidia", "opencode", "openrouter", "groq"]
# Proveedores que aceptan un modelo de vision configurable por variable de entorno.
TIENE_VAR_VISION = {"gemini", "nvidia", "openrouter", "groq"}
USER_AGENT = "korofin-check-providers/1.0"
PROMPT_CHAT = "Responde solo con la palabra: ok"
PROMPT_VISION = "Responde solo con una palabra: que color predomina en la imagen?"
MAX_CUERPO = 200


# --- Utilidades puras (cubiertas por test_check_providers.py) --------------------------------

def parse_env_text(texto):
    """Parser simple de `CLAVE=valor`. Ignora comentarios y lineas vacias; quita comillas."""
    resultado = {}
    for linea in texto.splitlines():
        linea = linea.strip()
        if not linea or linea.startswith("#") or "=" not in linea:
            continue
        if linea.startswith("export "):
            linea = linea[len("export "):].lstrip()
        clave, _, valor = linea.partition("=")
        clave = clave.strip()
        valor = valor.strip()
        if len(valor) >= 2 and valor[0] == valor[-1] and valor[0] in ("'", '"'):
            valor = valor[1:-1]
        elif " #" in valor:
            valor = valor.split(" #", 1)[0].rstrip()
        if clave:
            resultado[clave] = valor
    return resultado


def cargar_entorno(rutas_env, entorno=None):
    """Mezcla los .env existentes con el entorno; el entorno del proceso tiene prioridad."""
    entorno = os.environ if entorno is None else entorno
    mezcla = {}
    for ruta in rutas_env:
        try:
            p = Path(ruta)
            if p.is_file():
                mezcla.update(parse_env_text(p.read_text(encoding="utf-8", errors="replace")))
        except OSError:
            continue
    mezcla.update({k: v for k, v in entorno.items() if v != ""})
    return mezcla


def enmascarar_clave(clave):
    """Devuelve solo los ultimos 4 caracteres; nunca la clave completa."""
    if not clave:
        return ""
    if len(clave) < 12:
        return "****"
    return "****" + clave[-4:]


_PATRON_CLAVE = re.compile(
    r"(sk-[A-Za-z0-9_\-]{8,}|AIza[0-9A-Za-z_\-]{10,}|nvapi-[A-Za-z0-9_\-]{8,}|gsk_[A-Za-z0-9]{8,}"
    r"|Bearer\s+\S+|[A-Za-z0-9_\-]{32,})")


def sanitizar(texto, secretos=()):
    """Recorta a 200 caracteres y elimina claves conocidas o con forma de clave."""
    if not texto:
        return ""
    texto = " ".join(str(texto).split())
    for secreto in secretos:
        if secreto and len(secreto) >= 8:
            texto = texto.replace(secreto, "****")
    texto = _PATRON_CLAVE.sub("****", texto)
    return texto[:MAX_CUERPO] + ("..." if len(texto) > MAX_CUERPO else "")


def clasificar(status, cuerpo="", error=None):
    """Clasifica un resultado HTTP. Devuelve (codigo, etiqueta). Replica mapResponseException."""
    if error == "timeout":
        return "timeout", "timeout"
    if error:
        return "red", "sin conexion (" + error + ")"
    if status is not None and 200 <= status < 300:
        return "ok", "OK"
    if status in (401, 403):
        return "auth", "%d clave invalida o sin permiso" % status
    if status in (404, 410):
        return "modelo", "%d modelo inexistente o retirado" % status
    if status == 429:
        return "cuota", "429 cuota/limite"
    if status is not None and status >= 500:
        return "caido", "%d proveedor caido" % status
    if status == 400 and "model" in (cuerpo or "").lower():
        return "modelo", "400 modelo inexistente o no soportado"
    return "otro", "HTTP %s" % status


def pixel_png_data_uri(lado=32):
    """PNG rojo solido de lado x lado, como data URI base64 (sin dependencias)."""
    def chunk(tipo, datos):
        c = struct.pack(">I", len(datos)) + tipo + datos
        return c + struct.pack(">I", zlib.crc32(tipo + datos) & 0xFFFFFFFF)
    fila = b"\x00" + b"\xff\x00\x00" * lado
    cruda = fila * lado
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", struct.pack(">IIBBBBB", lado, lado, 8, 2, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(cruda))
           + chunk(b"IEND", b""))
    return "data:image/png;base64," + base64.b64encode(png).decode("ascii")


def resolver_proveedor(clave, entorno):
    """Devuelve dict con la configuracion efectiva, o None si no hay API key."""
    api_key = entorno.get(clave.upper() + "_API_KEY", "").strip()
    if not api_key:
        return None
    base, modelo_def, vision_def = CATALOGO[clave]
    modelo = entorno.get(clave.upper() + "_MODEL", "").strip() or modelo_def
    vision = None
    if clave in TIENE_VAR_VISION:
        vision = entorno.get(clave.upper() + "_VISION_MODEL", "").strip() or vision_def
    return {"nombre": clave, "base_url": base.rstrip("/"), "api_key": api_key,
            "modelo": modelo, "modelo_vision": vision}


def _parsear_orden(texto):
    if not texto:
        return None
    ordenado = []
    for crudo in texto.split(","):
        k = crudo.strip().lower()
        if k in CATALOGO and k not in ordenado:
            ordenado.append(k)
    if not ordenado:
        return None
    return ordenado + [k for k in PRIORIDAD_POR_DEFECTO if k not in ordenado]


def prioridad_efectiva(entorno, tarea=None):
    """Orden de intento: AI_TASK_PRIORITY_<TAREA> si existe, si no AI_PROVIDER_PRIORITY."""
    if tarea:
        orden = _parsear_orden(entorno.get("AI_TASK_PRIORITY_" + tarea.upper(), ""))
        if orden:
            return orden
    return _parsear_orden(entorno.get("AI_PROVIDER_PRIORITY", "")) or list(PRIORIDAD_POR_DEFECTO)


# Imagen real opcional para la prueba de vision (--imagen). Sin ella se usa un PNG minimo.
IMAGEN_REAL = {"uri": None}
PROMPT_RECIBO = ("Lee este recibo y responde en una sola linea con el comercio y el total, "
                 "con este formato: comercio=<...>; total=<...>")


def cargar_imagen_data_uri(ruta):
    """Lee una imagen y la devuelve como data URI. PNG/JPEG/WEBP pasan tal cual; otros
    formatos (p. ej. AVIF) se convierten a JPEG con Pillow, que es opcional."""
    base = Path(__file__).resolve().parents[2]
    candidata = Path(ruta)
    ruta = (candidata if candidata.is_absolute() else base / candidata).resolve()
    # Solo se leen imagenes dentro del repositorio: evita que una ruta arbitraria
    # (../../..) lea cualquier archivo del equipo.
    if not ruta.is_relative_to(base):
        raise SystemExit("La imagen debe estar dentro del repositorio (%s)." % base)
    if not ruta.is_file():
        raise SystemExit("No existe la imagen: %s" % ruta)
    crudo = ruta.read_bytes()
    tipos = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp"}
    tipo = tipos.get(ruta.suffix.lower())
    if tipo is None:
        try:
            from io import BytesIO
            from PIL import Image
        except ImportError:
            raise SystemExit("Para usar %s hace falta Pillow (pip install pillow) o una imagen PNG/JPEG."
                             % ruta.suffix)
        buf = BytesIO()
        Image.open(ruta).convert("RGB").save(buf, "JPEG", quality=90)
        crudo, tipo = buf.getvalue(), "image/jpeg"
    return "data:%s;base64,%s" % (tipo, base64.b64encode(crudo).decode("ascii"))


def diagnosticar_clave(clave, prefijo_esperado=None):
    """Describe la forma de una clave SIN revelarla: longitud y rarezas tipicas de un
    copiado mal hecho (espacios, comillas, saltos de linea, puntos suspensivos)."""
    problemas = []
    if clave != clave.strip():
        problemas.append("tiene espacios o saltos de linea en los extremos")
    if any(c in clave for c in "\"'` "):
        problemas.append("contiene comillas o espacios")
    if "..." in clave or "…" in clave:
        problemas.append("parece TRUNCADA (tiene puntos suspensivos)")
    if prefijo_esperado and not clave.strip().startswith(prefijo_esperado):
        problemas.append("no empieza por %r" % prefijo_esperado)
    return "longitud=%d; %s" % (len(clave), "; ".join(problemas) if problemas else "formato sin rarezas")


def armar_peticion_chat(proveedor, vision=False):
    """Arma (url, cabeceras, cuerpo) igual que AiChatClient.complete con un mensaje minimo."""
    modelo = proveedor["modelo_vision"] if vision else proveedor["modelo"]
    real = bool(vision and IMAGEN_REAL["uri"])
    if vision:
        contenido = [{"type": "text", "text": PROMPT_RECIBO if real else PROMPT_VISION},
                     {"type": "image_url",
                      "image_url": {"url": IMAGEN_REAL["uri"] if real else pixel_png_data_uri()}}]
    else:
        contenido = PROMPT_CHAT
    cuerpo = {"model": modelo, "messages": [{"role": "user", "content": contenido}],
              "stream": False, "max_tokens": 120 if real else 16}
    if proveedor["nombre"] == "nvidia":
        cuerpo["chat_template_kwargs"] = {"thinking": False}
    cabeceras = {"Authorization": "Bearer " + proveedor["api_key"],
                 "Content-Type": "application/json", "User-Agent": USER_AGENT}
    return proveedor["base_url"] + "/chat/completions", cabeceras, cuerpo


def armar_peticion_modelos(proveedor):
    cabeceras = {"Authorization": "Bearer " + proveedor["api_key"], "User-Agent": USER_AGENT}
    return proveedor["base_url"] + "/models", cabeceras


def parsear_modelos(proveedor_nombre, datos):
    """Normaliza la lista de /models a [{'id', 'vision', 'gratis'}]. vision puede ser None."""
    items = datos.get("data") if isinstance(datos, dict) else None
    if items is None and isinstance(datos, dict):
        items = datos.get("models")
    modelos = []
    for it in items or []:
        if not isinstance(it, dict) or not it.get("id") and not it.get("name"):
            continue
        mid = str(it.get("id") or it.get("name"))
        if mid.startswith("models/"):  # Gemini devuelve "models/gemini-..."
            mid = mid[len("models/"):]
        vision = None
        gratis = False
        arq = it.get("architecture")
        if isinstance(arq, dict) and isinstance(arq.get("input_modalities"), list):
            vision = "image" in arq["input_modalities"]
        precio = it.get("pricing")
        if isinstance(precio, dict) and str(precio.get("prompt")) in ("0", "0.0") \
                and str(precio.get("completion")) in ("0", "0.0"):
            gratis = True
        modelos.append({"id": mid, "vision": vision, "gratis": gratis})
    return modelos


_NO_CHAT = re.compile(r"embed|whisper|tts|speech|audio|guard|moderat|rerank|image-gen|imagen|"
                      r"veo|lyria|transcri|safety|reward|parse|clip|-vad|aqa|robotics", re.I)
_PINTA_VISION = re.compile(r"vision|(^|[-/_.])vl([-/_.]|$)|gemini|gemma-3|llava|pixtral|"
                           r"multimodal|-omni", re.I)


def _es_vision(modelo):
    if modelo["vision"] is not None:
        return modelo["vision"]
    return bool(_PINTA_VISION.search(modelo["id"]))


def sugerir_alternativas(proveedor_nombre, modelos, configurado, vision=False, maximo=3):
    """Hasta `maximo` modelos vigentes del mismo proveedor (chat o vision), sin el configurado."""
    candidatos = [m for m in modelos if m["id"] != configurado and not _NO_CHAT.search(m["id"])]
    if vision:
        candidatos = [m for m in candidatos if _es_vision(m)]
    prefijo = configurado.split("/")[0].split("-")[0].lower() if configurado else ""

    def puntaje(m):
        mid = m["id"].lower()
        p = 0
        if m["gratis"]:
            p += 3
        if prefijo and prefijo in mid:
            p += 2
        if re.search(r"flash|instruct|versatile|gpt-oss|nano|mini|lite", mid):
            p += 1
        if re.search(r"preview|exp|-latest$|deprecat", mid):
            p -= 1
        return (-p, mid)
    return [m["id"] for m in sorted(candidatos, key=puntaje)[:maximo]]


def variable_modelo(proveedor, vision):
    return proveedor.upper() + ("_VISION_MODEL" if vision else "_MODEL")


# --- Red -------------------------------------------------------------------------------------

def http_json(url, cabeceras, cuerpo=None, timeout=30):
    """Devuelve (status, texto, segundos, error). error in {None, 'timeout', '<detalle>'}."""
    datos = json.dumps(cuerpo).encode("utf-8") if cuerpo is not None else None
    req = urllib.request.Request(url, data=datos, headers=cabeceras,
                                 method="POST" if cuerpo is not None else "GET")
    t0 = time.monotonic()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.status, resp.read().decode("utf-8", "replace"), time.monotonic() - t0, None
    except urllib.error.HTTPError as ex:
        try:
            texto = ex.read().decode("utf-8", "replace")
        except OSError:
            texto = ""
        return ex.code, texto, time.monotonic() - t0, None
    except (socket.timeout, TimeoutError):
        return None, "", time.monotonic() - t0, "timeout"
    except urllib.error.URLError as ex:
        if isinstance(ex.reason, (socket.timeout, TimeoutError)):
            return None, "", time.monotonic() - t0, "timeout"
        return None, "", time.monotonic() - t0, type(ex.reason).__name__
    except OSError as ex:
        return None, "", time.monotonic() - t0, type(ex).__name__


def probar(proveedor, vision, timeout):
    """Una llamada de chat/vision. Devuelve dict con codigo, etiqueta, latencia y detalle."""
    url, cab, cuerpo = armar_peticion_chat(proveedor, vision)
    status, texto, seg, error = http_json(url, cab, cuerpo, timeout)
    # Algunos modelos nuevos exigen max_completion_tokens en vez de max_tokens.
    if status == 400 and "max_tokens" in texto and "max_completion_tokens" in texto:
        cuerpo["max_completion_tokens"] = cuerpo.pop("max_tokens")
        status, texto, seg, error = http_json(url, cab, cuerpo, timeout)
    codigo, etiqueta = clasificar(status, texto, error)
    if codigo == "ok":
        try:
            if not json.loads(texto).get("choices"):
                codigo, etiqueta = "caido", "200 sin respuesta (choices vacio)"
        except (ValueError, AttributeError):
            codigo, etiqueta = "otro", "200 con cuerpo no JSON"
    detalle = "" if codigo == "ok" else sanitizar(texto, [proveedor["api_key"]])
    respuesta = ""
    if codigo == "ok" and vision and IMAGEN_REAL["uri"]:
        try:
            msg = json.loads(texto)["choices"][0]["message"]
            respuesta = sanitizar(" ".join(str(msg.get("content") or "").split()), [proveedor["api_key"]])[:160]
        except (ValueError, KeyError, IndexError, TypeError, AttributeError):
            respuesta = ""
    return {"codigo": codigo, "estado": etiqueta, "latencia_ms": int(seg * 1000), "detalle": detalle,
            "respuesta": respuesta}


def listar_modelos(proveedor, timeout):
    """Devuelve (modelos|None, mensaje_error)."""
    url, cab = armar_peticion_modelos(proveedor)
    status, texto, _, error = http_json(url, cab, None, timeout)
    codigo, etiqueta = clasificar(status, texto, error)
    if codigo != "ok":
        return None, etiqueta
    try:
        return parsear_modelos(proveedor["nombre"], json.loads(texto)), ""
    except ValueError:
        return None, "lista de modelos no es JSON"


def comprobar_proveedor(proveedor, timeout):
    filas = []
    modelos, err_modelos = listar_modelos(proveedor, timeout)
    ids = {m["id"] for m in modelos} if modelos else set()
    tareas = [("chat", False, proveedor["modelo"])]
    if proveedor["modelo_vision"]:
        tareas.append(("vision", True, proveedor["modelo_vision"]))
    for tipo, vision, modelo in tareas:
        r = probar(proveedor, vision, timeout)
        fila = {"proveedor": proveedor["nombre"], "modelo": modelo, "tipo": tipo, **r,
                "en_lista": (modelo in ids) if modelos else None, "sugerencias": [],
                "recomendacion": ""}
        if r["codigo"] == "ok":
            fila["recomendacion"] = "ninguna"
        elif r["codigo"] == "auth":
            fila["recomendacion"] = "revisar %s_API_KEY" % proveedor["nombre"].upper()
            prefijos = {"opencode": "oc_sk_", "openrouter": "sk-or-", "groq": "gsk_", "nvidia": "nvapi-"}
            fila["diagnostico"] = diagnosticar_clave(proveedor["api_key"], prefijos.get(proveedor["nombre"]))
        elif r["codigo"] == "cuota":
            fila["recomendacion"] = "esperar o usar otro proveedor"
        elif r["codigo"] in ("caido", "timeout", "red"):
            fila["recomendacion"] = "reintentar luego"
        if r["codigo"] in ("modelo", "otro") or (modelos and modelo not in ids):
            if modelos:
                fila["sugerencias"] = sugerir_alternativas(proveedor["nombre"], modelos, modelo, vision)
                if fila["sugerencias"]:
                    fila["recomendacion"] = "cambiar %s a %s" % (
                        variable_modelo(proveedor["nombre"], vision), fila["sugerencias"][0])
            elif err_modelos and not fila["recomendacion"]:
                fila["recomendacion"] = "no se pudo listar modelos (%s)" % err_modelos
        filas.append(fila)
    return filas


# --- Salida ----------------------------------------------------------------------------------

def construir_resumen(filas, entorno):
    chat_ok = {f["proveedor"] for f in filas if f["tipo"] == "chat" and f["codigo"] == "ok"}
    vision_ok = {f["proveedor"] for f in filas if f["tipo"] == "vision" and f["codigo"] == "ok"}
    probados = {f["proveedor"] for f in filas}
    orden = [p for p in prioridad_efectiva(entorno) if p in probados]
    orden_vision = [p for p in prioridad_efectiva(entorno, "statement_extract") if p in probados]
    return {
        "sirven_chat": sorted(chat_ok),
        "sirven_vision": sorted(vision_ok),
        "primero_chat": next((p for p in orden if p in chat_ok), None),
        "primero_vision": next((p for p in orden_vision if p in vision_ok), None),
        "prioridad_efectiva": orden,
        "cambios": [{"variable": variable_modelo(f["proveedor"], f["tipo"] == "vision"),
                     "valor_sugerido": f["sugerencias"][0]}
                    for f in filas if f["codigo"] != "ok" and f["sugerencias"]],
    }


def imprimir_tabla(filas):
    cols = ["Proveedor", "Modelo", "Tipo", "Estado", "Latencia", "Recomendacion"]
    datos = [[f["proveedor"], f["modelo"], f["tipo"], f["estado"],
              "%d ms" % f["latencia_ms"], f["recomendacion"]] for f in filas]
    anchos = [max(len(c), *(len(r[i]) for r in datos)) for i, c in enumerate(cols)]
    linea = lambda r: "  ".join(v.ljust(anchos[i]) for i, v in enumerate(r)).rstrip()
    print(linea(cols))
    print("  ".join("-" * a for a in anchos))
    for r in datos:
        print(linea(r))
    for f in filas:
        if f["detalle"]:
            print("  [%s/%s] %s" % (f["proveedor"], f["tipo"], f["detalle"]))
        if f["sugerencias"]:
            print("  [%s/%s] alternativas vigentes: %s" % (
                f["proveedor"], f["tipo"], ", ".join(f["sugerencias"])))


def imprimir_resumen(resumen, hay_filas):
    print()
    print("Resumen")
    print("  Sirven para chat:   %s" % (", ".join(resumen["sirven_chat"]) or "ninguno"))
    print("  Sirven para vision: %s" % (", ".join(resumen["sirven_vision"]) or "ninguno"))
    print("  Primero en prioridad (chat):   %s" % (resumen["primero_chat"] or "ninguno"))
    print("  Primero en prioridad (vision): %s" % (resumen["primero_vision"] or "ninguno"))
    if resumen["cambios"]:
        print("  Cambios sugeridos:")
        for c in resumen["cambios"]:
            print("    %s=%s" % (c["variable"], c["valor_sugerido"]))
    elif hay_filas and not resumen["sirven_chat"]:
        print("  Ningun proveedor sirve: revisa claves, cuotas y modelos (ver docs/proveedores-ia.md).")


def main(argv=None):
    ap = argparse.ArgumentParser(
        description="Comprueba que proveedores y modelos de IA del backend siguen funcionando.")
    ap.add_argument("--solo", metavar="PROVEEDOR", choices=sorted(CATALOGO),
                    help="comprobar solo un proveedor (%s)" % ", ".join(sorted(CATALOGO)))
    ap.add_argument("--timeout", type=int, default=30, metavar="N",
                    help="segundos de espera por llamada (por defecto 30)")
    ap.add_argument("--json", action="store_true", help="salida en JSON en vez de tabla")
    ap.add_argument("--imagen", metavar="RUTA",
                    help="foto de un recibo para la prueba de vision (PNG/JPEG/WEBP/AVIF); "
                         "muestra lo que lee cada modelo")
    args = ap.parse_args(argv)
    if args.imagen:
        IMAGEN_REAL["uri"] = cargar_imagen_data_uri(args.imagen)

    raiz = Path(__file__).resolve().parents[2]
    entorno = cargar_entorno([raiz / "korofin-backend" / ".env", raiz / ".env"])
    proveedores = []
    for clave in prioridad_efectiva(entorno):
        if args.solo and clave != args.solo:
            continue
        p = resolver_proveedor(clave, entorno)
        if p:
            proveedores.append(p)

    if not proveedores:
        mensaje = "No hay proveedores configurados (ninguna variable <PROVEEDOR>_API_KEY con valor)."
        if args.json:
            print(json.dumps({"filas": [], "resumen": construir_resumen([], entorno),
                              "mensaje": mensaje}, ensure_ascii=False, indent=2))
        else:
            print(mensaje)
            print("Define las claves en el entorno o en korofin-backend/.env y vuelve a correr.")
        return 1

    filas = []
    for p in proveedores:
        if not args.json:
            print("Comprobando %s (clave %s)..." % (p["nombre"], enmascarar_clave(p["api_key"])),
                  file=sys.stderr)
        filas.extend(comprobar_proveedor(p, args.timeout))
    resumen = construir_resumen(filas, entorno)
    if args.json:
        print(json.dumps({"filas": filas, "resumen": resumen}, ensure_ascii=False, indent=2))
    else:
        imprimir_tabla(filas)
        for f in filas:
            if f.get("diagnostico"):
                print("  [%s] clave: %s" % (f["proveedor"], f["diagnostico"]))
        for f in filas:
            if f.get("respuesta"):
                print("  [%s/vision] leyo: %s" % (f["proveedor"], f["respuesta"]))
        imprimir_resumen(resumen, True)
    return 0 if resumen["sirven_chat"] else 1


if __name__ == "__main__":
    sys.exit(main())
