"""Arma hojas de contactos y GIFs a partir de las capturas del harness visual.

Uso (desde korofin_mobile/):

    KOROFIN_VISUAL=1 flutter test test/visual
    python tool/visual/make_sheets.py

Lee build/visual/<light|dark>/NN-nombre.png y escribe en build/visual/:
sheet-light.png, sheet-dark.png, tour-light.gif y tour-dark.gif.
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "build" / "visual"
MODES = {
    "light": {"bg": (236, 238, 242), "fg": (20, 24, 34)},
    "dark": {"bg": (16, 18, 24), "fg": (230, 233, 240)},
}

COLUMNS = 6
THUMB_W = 260  # ancho de cada miniatura en la hoja (alto proporcional)
GAP = 18
CAPTION_H = 34
FRAME_MS = 1500
GIF_W = 390  # lógico: mitad del PNG de 780 px


def load_font(size: int) -> ImageFont.ImageFont:
    for name in ("segoeui.ttf", "arial.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default(size)


def shots(mode: str) -> list[Path]:
    return sorted((OUT / mode).glob("[0-9][0-9]-*.png"))


def label(path: Path) -> str:
    return path.stem


def contact_sheet(mode: str, files: list[Path]) -> Path:
    colors = MODES[mode]
    first = Image.open(files[0])
    thumb_h = round(first.height * THUMB_W / first.width)
    rows = -(-len(files) // COLUMNS)
    width = GAP + COLUMNS * (THUMB_W + GAP)
    height = GAP + rows * (thumb_h + CAPTION_H + GAP)
    sheet = Image.new("RGB", (width, height), colors["bg"])
    draw = ImageDraw.Draw(sheet)
    font = load_font(15)

    for i, path in enumerate(files):
        col, row = i % COLUMNS, i // COLUMNS
        x = GAP + col * (THUMB_W + GAP)
        y = GAP + row * (thumb_h + CAPTION_H + GAP)
        with Image.open(path) as img:
            thumb = img.convert("RGB").resize((THUMB_W, thumb_h), Image.LANCZOS)
        sheet.paste(thumb, (x, y))
        draw.rectangle((x - 1, y - 1, x + THUMB_W, y + thumb_h), outline=(110, 116, 130))
        draw.text((x, y + thumb_h + 8), label(path), fill=colors["fg"], font=font)

    target = OUT / f"sheet-{mode}.png"
    sheet.save(target, optimize=True)
    return target


def tour_gif(mode: str, files: list[Path]) -> Path:
    frames: list[Image.Image] = []
    font = load_font(13)
    for path in files:
        with Image.open(path) as img:
            frame = img.convert("RGB")
            height = round(frame.height * GIF_W / frame.width)
            frame = frame.resize((GIF_W, height), Image.LANCZOS)
        # Etiqueta chica arriba a la derecha para saber qué pantalla es.
        draw = ImageDraw.Draw(frame, "RGBA")
        text = label(path)
        box = draw.textbbox((0, 0), text, font=font)
        w, h = box[2] - box[0], box[3] - box[1]
        draw.rounded_rectangle((GIF_W - w - 20, 4, GIF_W - 4, h + 14), 6, fill=(0, 0, 0, 150))
        draw.text((GIF_W - w - 12, 8), text, fill=(255, 255, 255), font=font)
        frames.append(frame.quantize(colors=128, method=Image.MEDIANCUT, dither=Image.NONE))

    target = OUT / f"tour-{mode}.gif"
    frames[0].save(
        target,
        save_all=True,
        append_images=frames[1:],
        duration=FRAME_MS,
        loop=0,
        optimize=True,
        disposal=2,
    )
    return target


def main() -> int:
    ok = False
    for mode in MODES:
        files = shots(mode)
        if not files:
            print(f"[{mode}] sin capturas en {OUT / mode}; corré antes KOROFIN_VISUAL=1 flutter test test/visual")
            continue
        ok = True
        print(f"[{mode}] {len(files)} pantallas")
        print("  ", contact_sheet(mode, files))
        print("  ", tour_gif(mode, files))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
