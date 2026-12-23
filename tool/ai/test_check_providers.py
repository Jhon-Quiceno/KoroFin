"""Pruebas sin red de check_providers.py. Correr: python -m unittest tool/ai/test_check_providers.py"""

import base64
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_providers as cp  # noqa: E402

CLAVE_FALSA = "sk-FAKEKEY1234567890abcdefXYZ9"


class ParserEnvTest(unittest.TestCase):
    def test_parsea_pares_comentarios_y_comillas(self):
        texto = "# comentario\n\nGEMINI_API_KEY=abc123\nexport GROQ_MODEL='m/x'\nA=\"b c\"\nB=v # nota\nlinea_rota\n"
        r = cp.parse_env_text(texto)
        self.assertEqual(r["GEMINI_API_KEY"], "abc123")
        self.assertEqual(r["GROQ_MODEL"], "m/x")
        self.assertEqual(r["A"], "b c")
        self.assertEqual(r["B"], "v")
        self.assertNotIn("linea_rota", r)

    def test_entorno_tiene_prioridad_sobre_archivo(self):
        with tempfile.TemporaryDirectory() as d:
            ruta = Path(d) / ".env"
            ruta.write_text("GEMINI_API_KEY=delarchivo\nGROQ_API_KEY=g\n", encoding="utf-8")
            r = cp.cargar_entorno([ruta, Path(d) / "noexiste"], {"GEMINI_API_KEY": "delentorno"})
            self.assertEqual(r["GEMINI_API_KEY"], "delentorno")
            self.assertEqual(r["GROQ_API_KEY"], "g")


class ClasificacionTest(unittest.TestCase):
    def test_codigos(self):
        casos = [(200, "ok"), (401, "auth"), (403, "auth"), (404, "modelo"),
                 (410, "modelo"), (429, "cuota"), (500, "caido"), (503, "caido"), (418, "otro")]
        for status, esperado in casos:
            self.assertEqual(cp.clasificar(status)[0], esperado, status)

    def test_400_con_model_es_modelo_y_sin_model_es_otro(self):
        self.assertEqual(cp.clasificar(400, "The model does not exist")[0], "modelo")
        self.assertEqual(cp.clasificar(400, "bad json")[0], "otro")

    def test_errores_de_red(self):
        self.assertEqual(cp.clasificar(None, "", "timeout")[0], "timeout")
        self.assertEqual(cp.clasificar(None, "", "gaierror")[0], "red")


class EnmascaradoTest(unittest.TestCase):
    def test_nunca_sale_la_clave_completa(self):
        m = cp.enmascarar_clave(CLAVE_FALSA)
        self.assertEqual(m, "****XYZ9")
        self.assertNotIn(CLAVE_FALSA, m)
        self.assertEqual(cp.enmascarar_clave("corta"), "****")
        self.assertEqual(cp.enmascarar_clave(""), "")

    def test_sanitizar_quita_clave_conocida_y_recorta(self):
        cuerpo = '{"error":"clave %s invalida"} ' % CLAVE_FALSA + "x" * 500
        s = cp.sanitizar(cuerpo, [CLAVE_FALSA])
        self.assertNotIn(CLAVE_FALSA, s)
        self.assertLessEqual(len(s), cp.MAX_CUERPO + 3)

    def test_sanitizar_quita_cosas_con_forma_de_clave(self):
        for crudo in ("AIzaSyA1234567890abcdefghij", "nvapi-abcdefgh12345678", "gsk_abcdefgh12345678",
                      "Bearer abcdef", "A" * 40):
            self.assertIn("****", cp.sanitizar("fallo " + crudo))
            self.assertNotIn(crudo, cp.sanitizar("fallo " + crudo))


class PeticionesTest(unittest.TestCase):
    def setUp(self):
        self.env = {"GEMINI_API_KEY": CLAVE_FALSA, "NVIDIA_API_KEY": "nvapi-xxxxxxxxxxxx",
                    "GROQ_API_KEY": "gsk_xxxxxxxxxxxx", "GROQ_VISION_MODEL": "otro-modelo",
                    "OPENCODE_API_KEY": "oc_sk_xxxxxxxxxxxx", "OPENCODE_VISION_MODEL": "ignorado"}

    def test_resolver_usa_defaults_y_sin_clave_es_none(self):
        g = cp.resolver_proveedor("gemini", self.env)
        self.assertEqual(g["modelo"], "gemini-3.5-flash")
        self.assertEqual(g["modelo_vision"], "gemini-3.5-flash")
        self.assertIsNone(cp.resolver_proveedor("openrouter", self.env))
        self.assertEqual(cp.resolver_proveedor("groq", self.env)["modelo_vision"], "otro-modelo")
        self.assertIsNone(cp.resolver_proveedor("opencode", self.env)["modelo_vision"])

    def test_peticion_chat_gemini(self):
        url, cab, cuerpo = cp.armar_peticion_chat(cp.resolver_proveedor("gemini", self.env))
        self.assertEqual(url, "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions")
        self.assertEqual(cab["Authorization"], "Bearer " + CLAVE_FALSA)
        self.assertEqual(cuerpo["model"], "gemini-3.5-flash")
        self.assertIsInstance(cuerpo["messages"][0]["content"], str)
        self.assertLessEqual(cuerpo["max_tokens"], 32)
        self.assertNotIn("chat_template_kwargs", cuerpo)

    def test_nvidia_desactiva_thinking(self):
        _, _, cuerpo = cp.armar_peticion_chat(cp.resolver_proveedor("nvidia", self.env))
        self.assertEqual(cuerpo["chat_template_kwargs"], {"thinking": False})

    def test_peticion_vision_lleva_imagen_base64_valida(self):
        _, _, cuerpo = cp.armar_peticion_chat(cp.resolver_proveedor("gemini", self.env), vision=True)
        partes = cuerpo["messages"][0]["content"]
        self.assertEqual([p["type"] for p in partes], ["text", "image_url"])
        uri = partes[1]["image_url"]["url"]
        self.assertTrue(uri.startswith("data:image/png;base64,"))
        self.assertTrue(base64.b64decode(uri.split(",", 1)[1]).startswith(b"\x89PNG"))
        json.dumps(cuerpo)  # serializable

    def test_peticion_modelos(self):
        url, cab = cp.armar_peticion_modelos(cp.resolver_proveedor("groq", self.env))
        self.assertEqual(url, "https://api.groq.com/openai/v1/models")
        self.assertTrue(cab["Authorization"].startswith("Bearer "))


class PrioridadYModelosTest(unittest.TestCase):
    def test_prioridad_por_defecto_y_configurada(self):
        self.assertEqual(cp.prioridad_efectiva({}), cp.PRIORIDAD_POR_DEFECTO)
        orden = cp.prioridad_efectiva({"AI_PROVIDER_PRIORITY": "groq, nvidia,x"})
        self.assertEqual(orden[:2], ["groq", "nvidia"])
        self.assertEqual(sorted(orden), sorted(cp.PRIORIDAD_POR_DEFECTO))

    def test_prioridad_por_tarea(self):
        env = {"AI_PROVIDER_PRIORITY": "gemini", "AI_TASK_PRIORITY_STATEMENT_EXTRACT": "openrouter"}
        self.assertEqual(cp.prioridad_efectiva(env, "statement_extract")[0], "openrouter")
        self.assertEqual(cp.prioridad_efectiva(env, "chat")[0], "gemini")

    def test_parsear_modelos_normaliza_gemini_y_openrouter(self):
        g = cp.parsear_modelos("gemini", {"data": [{"id": "models/gemini-x"}]})
        self.assertEqual(g[0]["id"], "gemini-x")
        o = cp.parsear_modelos("openrouter", {"data": [{
            "id": "a/b", "architecture": {"input_modalities": ["text", "image"]},
            "pricing": {"prompt": "0", "completion": "0"}}]})
        self.assertTrue(o[0]["vision"])
        self.assertTrue(o[0]["gratis"])

    def test_sugerencias_excluyen_configurado_y_no_chat(self):
        modelos = [{"id": n, "vision": None, "gratis": False} for n in
                   ["gemini-old", "gemini-2-flash", "gemini-embedding-001", "gemini-pro-vision-x", "otro"]]
        s = cp.sugerir_alternativas("gemini", modelos, "gemini-old")
        self.assertNotIn("gemini-old", s)
        self.assertNotIn("gemini-embedding-001", s)
        self.assertEqual(s[0], "gemini-2-flash")
        self.assertLessEqual(len(s), 3)

    def test_sugerencias_de_vision_filtran(self):
        modelos = [{"id": "a-texto", "vision": False, "gratis": False},
                   {"id": "b-vl", "vision": True, "gratis": False}]
        self.assertEqual(cp.sugerir_alternativas("openrouter", modelos, "x", vision=True), ["b-vl"])


class SalidaLimpiaTest(unittest.TestCase):
    def test_sin_claves_termina_con_codigo_1_y_mensaje(self):
        import contextlib
        import io
        previo = {k: os.environ.pop(k) for k in list(os.environ) if k.endswith("_API_KEY")}
        original = cp.cargar_entorno
        cp.cargar_entorno = lambda rutas, entorno=None: {}
        try:
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                codigo = cp.main([])
        finally:
            cp.cargar_entorno = original
            os.environ.update(previo)
        self.assertEqual(codigo, 1)
        self.assertIn("No hay proveedores configurados", buf.getvalue())


class DiagnosticoClaveTest(unittest.TestCase):
    def test_no_revela_la_clave_y_detecta_rarezas(self):
        d = cp.diagnosticar_clave("oc_sk_ABCDEF123456", "oc_sk_")
        self.assertIn("longitud=18", d)
        self.assertIn("sin rarezas", d)
        self.assertNotIn("ABCDEF", d)

    def test_detecta_truncada_y_espacios(self):
        d = cp.diagnosticar_clave(' "oc_sk_3ee8... ', "oc_sk_")
        self.assertIn("TRUNCADA", d)
        self.assertIn("comillas", d)
        self.assertIn("extremos", d)


if __name__ == "__main__":
    unittest.main()
