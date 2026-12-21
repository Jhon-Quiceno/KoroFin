# Harness de capturas visuales

Dibuja cada pantalla de la app (claro y oscuro, 390x844 lógicos, pixelRatio 2)
con datos de ejemplo y un backend falso, sin emulador ni dispositivo.

```bash
cd korofin_mobile
KOROFIN_VISUAL=1 flutter test test/visual     # genera build/visual/<light|dark>/NN-nombre.png
python tool/visual/make_sheets.py             # sheet-*.png y tour-*.gif (requiere Pillow)
```

Sin `KOROFIN_VISUAL` la suite se salta, así que `flutter test` normal no se
ralentiza. En PowerShell: `$env:KOROFIN_VISUAL=1; flutter test test/visual`.

- `screens_visual_test.dart`: lista de pantallas (`_shots`) y hojas modales.
  Para agregar una, sumá un `_Shot` con su ruta y, si hace falta, una acción.
- `support/fake_backend.dart`: `HttpClientAdapter` de Dio que enruta por
  método + path. Si una pantalla pide un endpoint sin ruta, el test imprime
  `rutas sin respuesta` y el backend contesta 404.
- `support/fixtures.dart`: datos de ejemplo (COP, español).
- `support/visual_harness.dart`: carga de fuentes (Geist, Hanken Grotesk,
  Material Icons), providers falsos y captura con `RepaintBoundary`.

Las aserciones de layout del framework (overflow, etc.) no frenan la captura:
se imprimen como `[visual] AVISO ...`.

No cubre: cámara y galería reales (se captura el estado inicial de
`/receipt-scan`), selector de archivos (estado inicial de
`/import-statement`) ni el listener de notificaciones de Nequi (fake sin
permiso concedido).
