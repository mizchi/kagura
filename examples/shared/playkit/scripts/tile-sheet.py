#!/usr/bin/env python3
"""Render a labelled index of the tiles `Canvas::tile` can draw.

    python3 scripts/tile-sheet.py output-directory

Every tile is labelled "column,row", the pair `Canvas::tile` takes.
"""

import pathlib
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = pathlib.Path(__file__).resolve().parent.parent
TILES = HERE.parents[2] / "assets/kenney_1bit/monochrome_packed.png"
ROWS = 22
CELL = 52
LABEL = 12


def sheet(tiles, font, columns, path):
    image = Image.new("RGB", (26 + len(columns) * CELL, 14 + ROWS * (CELL + LABEL)), (20, 20, 30))
    draw = ImageDraw.Draw(image)
    for i, column in enumerate(columns):
        for row in range(ROWS):
            box = (column * 16, row * 16, column * 16 + 16, row * 16 + 16)
            tile = tiles.crop(box).resize((48, 48), Image.NEAREST)
            x, y = 26 + i * CELL, 14 + row * (CELL + LABEL)
            image.paste(tile.convert("RGB"), (x, y))
            draw.text((x + 2, y + 48), f"{column},{row}", fill=(255, 220, 90), font=font)
    image.save(path)


def main():
    out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    out.mkdir(parents=True, exist_ok=True)
    tiles = Image.open(TILES).convert("L")
    font = ImageFont.load_default(11)
    for name, columns in (("a", range(0, 17)), ("b", range(17, 33)), ("c", range(33, 49))):
        sheet(tiles, font, columns, out / f"tiles_{name}.png")


if __name__ == "__main__":
    main()
