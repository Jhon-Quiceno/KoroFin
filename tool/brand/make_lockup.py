"""Genera los lockups horizontales de KoroFin con el nombre en Geist convertido a trazos.

Uso: python tool/brand/make_lockup.py   (requiere fonttools)
Salida: design/identidad/korofin-lockup*.svg
"""
from pathlib import Path

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parents[2]
FONT = ROOT / "korofin_mobile" / "assets" / "fonts" / "Geist.ttf"
OUT = ROOT / "design" / "identidad"

# Símbolo (lienzo 256) — misma geometría que korofin-symbol.svg.
SYMBOL = (
    '<path fill="none" stroke="{ink}" stroke-width="36" stroke-linecap="round" '
    'stroke-linejoin="round" d="M67 57V217M143 89L95 137L171 213"/>'
    '<circle fill="{coin}" cx="181" cy="51" r="26"/>'
)
WEIGHT = 600
TEXT_HEIGHT = 112  # altura de la x-height+ascendente aprox. en unidades del lienzo
GAP = 34


def wordmark_path(text: str):
    font = instancer.instantiateVariableFont(TTFont(FONT), {"wght": WEIGHT})
    gs = font.getGlyphSet()
    cmap = font.getBestCmap()
    upm = font["head"].unitsPerEm
    cap = font["OS/2"].sCapHeight or 0.7 * upm
    scale = TEXT_HEIGHT / cap
    tracking = -0.02 * upm
    pen = SVGPathPen(gs)
    x = 0.0
    for ch in text:
        name = cmap[ord(ch)]
        # Se invierte Y: las fuentes crecen hacia arriba, el SVG hacia abajo.
        tp = TransformPen(pen, (scale, 0, 0, -scale, x * scale, 0))
        gs[name].draw(tp)
        x += gs[name].width + tracking
    return pen.getCommands(), (x - tracking) * scale


def build(ink: str, coin: str, text: str, name: str):
    d, width = wordmark_path("KoroFin")
    # Base del texto alineada con la base de la K del símbolo (y = 217 + 18 de trazo).
    base = 217 + 18
    x0 = 256 - 40 + GAP  # el símbolo ocupa ~x 49..207; deja aire
    total = x0 + width + 24
    svg = (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {total:.0f} 256" '
        f'width="{total:.0f}" height="256" role="img" aria-labelledby="title">\n'
        f'  <title id="title">KoroFin</title>\n  {SYMBOL.format(ink=ink, coin=coin)}\n'
        f'  <path fill="{text}" transform="translate({x0 - 20:.1f} {base})" d="{d}"/>\n</svg>\n'
    )
    (OUT / name).write_text(svg, encoding="utf-8")


if __name__ == "__main__":
    build("#0A0A0A", "#059669", "#0A0A0A", "korofin-lockup.svg")
    build("#F5F5F5", "#6EE7B7", "#F5F5F5", "korofin-lockup-reversed.svg")
    build("#0A0A0A", "#0A0A0A", "#0A0A0A", "korofin-lockup-black.svg")
    build("#FFFFFF", "#FFFFFF", "#FFFFFF", "korofin-lockup-white.svg")
    print("ok")
