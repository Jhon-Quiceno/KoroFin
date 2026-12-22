"""Regenera los íconos de KoroFin (Android + iOS) desde la geometría del símbolo.

Uso: python tool/brand/make_icons.py   (requiere Pillow)

Geometría = design/identidad/korofin-symbol.svg (lienzo 256): trazo de 36 con
puntas redondas (tallo, brazo superior, brazo inferior) + moneda r=26.
"""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "korofin_mobile"
RES = APP / "android" / "app" / "src" / "main" / "res"
IOS = APP / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"

BG = (10, 10, 10, 255)  # #0A0A0A
INK = (245, 245, 245, 255)  # plata
COIN = (110, 231, 183, 255)  # menta #6EE7B7
MONO = (255, 255, 255, 255)

STROKE = 36
STEM = [(67, 57), (67, 217)]
ARMS = [(143, 89), (95, 137), (171, 213)]
COIN_C, COIN_R = (181, 51), 26
# Caja del símbolo y su centro (para centrarlo ópticamente).
BBOX = (49, 25, 207, 235)
SS = 4  # supersampling


def _stroke(d, pts, w, fill):
    r = w / 2
    for a, b in zip(pts, pts[1:]):
        d.line([a, b], fill=fill, width=round(w))
    for x, y in pts:
        d.ellipse([x - r, y - r, x + r, y + r], fill=fill)


def draw_mark(size, mark_height_frac, ink, coin, bg=None):
    """Dibuja el símbolo centrado en un lienzo size x size; alto = frac * size."""
    big = size * SS
    img = Image.new("RGBA", (big, big), bg or (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    bw, bh = BBOX[2] - BBOX[0], BBOX[3] - BBOX[1]
    s = big * mark_height_frac / bh
    ox = big / 2 - (BBOX[0] + bw / 2) * s
    oy = big / 2 - (BBOX[1] + bh / 2) * s

    def t(p):
        return (p[0] * s + ox, p[1] * s + oy)

    _stroke(d, [t(p) for p in STEM], STROKE * s, ink)
    _stroke(d, [t(p) for p in ARMS], STROKE * s, ink)
    cx, cy = t(COIN_C)
    r = COIN_R * s
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=coin)
    return img.resize((size, size), Image.LANCZOS)


def save(img, path, flatten=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    if flatten:
        base = Image.new("RGB", img.size, BG[:3])
        base.paste(img, mask=img.split()[3])
        img = base
    img.save(path, optimize=True)


def android():
    # Adaptativo: lienzo de 108 dp; zona segura = círculo de 66 dp. El símbolo
    # (media diagonal ~130 u de 256) cabe con alto de 52 dp => 0.48 del lienzo.
    adaptive = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}
    legacy = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    for dpi, px in adaptive.items():
        save(draw_mark(px, 0.48, INK, COIN), RES / f"mipmap-{dpi}" / "ic_launcher_foreground.png")
        save(draw_mark(px, 0.48, MONO, MONO), RES / f"mipmap-{dpi}" / "ic_launcher_monochrome.png")
    for dpi, px in legacy.items():
        # Ícono clásico: cuadrado de esquinas redondeadas con el símbolo al 56 %.
        img = draw_mark(px, 0.56, INK, COIN, BG)
        mask = Image.new("L", (px * SS, px * SS), 0)
        ImageDraw.Draw(mask).rounded_rectangle(
            [0, 0, px * SS - 1, px * SS - 1], radius=px * SS * 0.22, fill=255
        )
        img.putalpha(mask.resize((px, px), Image.LANCZOS))
        save(img, RES / f"mipmap-{dpi}" / "ic_launcher.png")

    (RES / "values" / "colors.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        "    <!-- Fondo del ícono: negro obsidiana del sistema Premium Fintech OS. -->\n"
        '    <color name="ic_launcher_background">#0A0A0A</color>\n</resources>\n',
        encoding="utf-8",
    )
    (RES / "mipmap-anydpi-v26" / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<!-- Icono adaptativo (Android 8+): el sistema recorta el fondo con la forma del launcher.\n"
        "     El monocromo (Android 13+) lo usan los íconos temáticos. -->\n"
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n'
        "</adaptive-icon>\n",
        encoding="utf-8",
    )


def ios():
    # Nombre -> px = lado(pt) * escala. iOS exige PNG sin transparencia.
    sizes = {
        "20x20@1x": 20, "20x20@2x": 40, "20x20@3x": 60,
        "29x29@1x": 29, "29x29@2x": 58, "29x29@3x": 87,
        "40x40@1x": 40, "40x40@2x": 80, "40x40@3x": 120,
        "60x60@2x": 120, "60x60@3x": 180,
        "76x76@1x": 76, "76x76@2x": 152, "83.5x83.5@2x": 167,
        "1024x1024@1x": 1024,
    }
    for name, px in sizes.items():
        img = draw_mark(px, 0.58, INK, COIN, BG)
        save(img, IOS / f"Icon-App-{name}.png", flatten=True)


if __name__ == "__main__":
    android()
    ios()
    print("ok")
