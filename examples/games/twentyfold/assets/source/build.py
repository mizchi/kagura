#!/usr/bin/env python3
"""Turn the generated sheets into the game's atlases.

    python3 assets/source/build.py <folder with the generated sheets> [--proof proof.png]

The sheets are what the prompts in `prompts.json` returned, named after their
key there (`heroes_a_0.png`, `heroes_a_attack_0.png`, ...). They are too large to
keep in the repository. This script takes the flat background away, repaints
what has to look different, trims every figure, packs them into `assets/*.png`
and writes where each one is to `sheets_generated.mbt`.

Needs Pillow, numpy, scipy and opencv-python-headless.
"""

import argparse
import json
import subprocess
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).resolve().parent
GAME = HERE.parent.parent
OUT = GAME / "assets"

# Figures are packed at this many pixels for one pixel of a sheet.
UNIT_SCALE = 0.212
BOSS_SCALE = 0.25
PAGE = 1024


def load(raw, name):
    return np.asarray(Image.open(raw / f"{name}_0.png").convert("RGB")).astype(np.float32)


def background(image, pale):
    """Pixels of the flat background: magenta, or a pale pink one."""
    if pale:
        key = np.median(image[:12, :].reshape(-1, 3), axis=0)
        near = np.abs(image - key).max(axis=2) < 26
        labels, _ = ndimage.label(near)
        sizes = np.bincount(labels.ravel())
        keep = sizes > 900
        keep[0] = False
        return keep[labels]
    r, g, b = image[..., 0], image[..., 1], image[..., 2]
    # Real violets and roses are never this far from green in both channels.
    return np.minimum(r, b) - g > 105


def cut_out(image, pale=False, grow=2, drop=60):
    """RGBA with the background gone and no tint of it left on the edges."""
    solid = ~background(image, pale)
    solid = ndimage.binary_erosion(solid, iterations=grow)
    labels, _ = ndimage.label(solid, structure=np.ones((3, 3)))
    sizes = np.bincount(labels.ravel())
    keep = sizes > drop
    keep[0] = False
    solid = keep[labels]
    return np.dstack([image, solid * 255.0]).astype(np.float32)


def bleed(rgba):
    """Give transparent pixels the color of the nearest solid one, so smooth
    sampling at an edge mixes in no foreign color."""
    solid = rgba[..., 3] > 8
    if not solid.any():
        return rgba
    index = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    out = rgba.copy()
    out[..., :3] = rgba[..., :3][index[0], index[1]]
    return out


def shrink(rgba, scale):
    """Scale down by area, with alpha weighing the colors."""
    alpha = rgba[..., 3:] / 255
    size = (max(1, round(rgba.shape[1] * scale)), max(1, round(rgba.shape[0] * scale)))
    small = cv2.resize(np.dstack([rgba[..., :3] * alpha, rgba[..., 3]]), size, interpolation=cv2.INTER_AREA)
    a = small[..., 3:] / 255
    out = np.dstack([np.where(a > 0.02, small[..., :3] / np.maximum(a, 0.02), 0), small[..., 3]])
    # Figures keep a firm outline.
    out[..., 3] = np.clip((out[..., 3] - 40) * 1.35, 0, 255)
    return out


def reduce_colors(rgba, colors):
    """Few colors per figure: clean flats, and a smaller file."""
    solid = rgba[..., 3] > 8
    rgb = Image.fromarray(np.clip(rgba[..., :3], 0, 255).astype(np.uint8))
    flat = np.asarray(rgb)[solid][None]
    if flat.size == 0:
        return rgba
    palette = Image.fromarray(flat).quantize(colors, method=Image.Quantize.MEDIANCUT, kmeans=2)
    few = np.asarray(rgb.quantize(palette=palette, dither=Image.Dither.NONE).convert("RGB"))
    alpha = np.round(rgba[..., 3] / 17) * 17
    return np.dstack([few, alpha]).astype(np.float32)


def trim(rgba):
    ys, xs = np.nonzero(rgba[..., 3] > 8)
    return rgba[ys.min():ys.max() + 1, xs.min():xs.max() + 1]


def figures(rgba, columns, rows):
    """One picture per cell. A blade reaching over the line stays whole: each
    connected piece belongs to the cell that holds most of it. Two figures that
    touch are parted at the line."""
    h, w = rgba.shape[:2]
    solid = rgba[..., 3] > 0
    labels, count = ndimage.label(ndimage.binary_dilation(solid, iterations=3))
    ys, xs = np.mgrid[0:h, 0:w]
    home = np.minimum(ys * rows // h, rows - 1) * columns + np.minimum(xs * columns // w, columns - 1)
    share = np.zeros((count + 1, columns * rows))
    np.add.at(share, (labels[solid], home[solid]), 1)
    owner = share.argmax(axis=1)
    ranked = np.sort(share, axis=1)
    shared = ranked[:, -2] > ranked[:, -1] * 0.3
    cell_of = np.where(shared[labels], home, owner[labels])
    cells = []
    for index in range(columns * rows):
        cell = np.zeros_like(rgba)
        mine = solid & (cell_of == index)
        cell[mine] = rgba[mine]
        cells.append(cell)
    return cells


def foot(rgba):
    """Where a trimmed figure stands: the middle of its lowest rows."""
    band = rgba[-max(3, rgba.shape[0] // 14):, :, 3] > 60
    xs = np.nonzero(band)[1]
    return float((xs.min() + xs.max()) / 2) if xs.size else rgba.shape[1] / 2


# --- Repainting -----------------------------------------------------------------


def luminance(rgb):
    return rgb @ np.array([0.3, 0.59, 0.11], dtype=np.float32)


def ramp(light, stops):
    """Color for each brightness, between (brightness, color) stops."""
    xs = [stop[0] for stop in stops]
    return np.dstack([np.interp(light, xs, [stop[1][c] for stop in stops]) for c in range(3)])


def repaint_tactician(image, x0, y0):
    """Silver hair and plain eyes in place of black hair and round glasses."""
    view = image[y0:y0 + 768, x0:x0 + 688]
    rgb = view.copy()
    light = luminance(rgb)
    ys, xs = np.mgrid[0:768, 0:688]
    spread = rgb.max(axis=2) - rgb.min(axis=2)
    violet = rgb[..., 2] >= rgb[..., 1] - 2
    hair = (ys < 292) & (xs > 196) & (xs < 545) & (spread < 34) & violet & (light > 52) & (light < 175)
    # The lenses and brows are as gray as the hair.
    face = (xs > 318) & (xs < 506) & (ys > 205)
    hair &= ~face
    hair = ndimage.binary_opening(hair, iterations=1)
    colors = ramp(light, [(50, (92, 98, 138)), (80, (150, 160, 200)), (110, (196, 208, 234)), (170, (244, 250, 255))])
    view[hair] = colors[hair]
    skin = np.array([252, 190, 152], dtype=np.float32)
    shade = np.array([240, 168, 134], dtype=np.float32)
    for cx, cy, r in ((381, 270, 42), (470, 267, 42)):
        lens = ((xs - cx) ** 2 + (ys - cy) ** 2 < r * r) & (xs < 496)
        view[lens] = skin
    view[(ys > 252) & (ys < 279) & (xs > 316) & (xs < 350)] = skin
    view[(ys > 256) & (ys < 274) & (xs > 412) & (xs < 440)] = skin
    view[(ys > 280) & (ys < 292) & (xs > 340) & (xs < 372)] = shade
    dark = np.array([58, 32, 44], dtype=np.float32)
    for cx in (386, 468):
        view[((xs - cx) / 10.5) ** 2 + ((ys - 262) / 21) ** 2 < 1] = dark
        view[((xs - cx - 3) / 3.5) ** 2 + ((ys - 252) / 5) ** 2 < 1] = (255, 250, 245)


def repaint_knight(image, x0, y0):
    """Wine-red hair in place of silver."""
    view = image[y0:y0 + 768, x0:x0 + 688]
    light = luminance(view)
    warm = view[..., 0] - view[..., 2]
    ys, xs = np.mgrid[0:768, 0:688]
    hair = (ys > 70) & (ys < 480) & (xs > 150) & (xs < 480) & (warm > 9) & (warm < 62) & (light > 70)
    # Skin is as bright as the hair, but rosier.
    hair &= (light < 150) | (view[..., 1] - view[..., 2] >= 10)
    hair = ndimage.binary_closing(ndimage.binary_opening(hair, iterations=1), iterations=2)
    labels, _ = ndimage.label(hair)
    sizes = np.bincount(labels.ravel())
    keep = sizes > 400
    keep[0] = False
    hair = keep[labels]
    colors = ramp(light, [(60, (70, 14, 34)), (110, (128, 26, 48)), (165, (182, 50, 62)), (220, (232, 116, 104))])
    view[hair] = colors[hair]


# --- Sheets ---------------------------------------------------------------------


def unit_sheet(raw, name, columns, rows):
    image = load(raw, name).copy()
    if name.startswith("heroes_c"):
        repaint_tactician(image, 0, 768)
    if name.startswith("heroes_d"):
        repaint_knight(image, 1376, 0)
    pale = name == "heroes_b_attack"
    rgba = cut_out(image, pale, grow=3 if pale else 2)
    cells = figures(rgba, columns, rows)
    if name == "heroes_d_attack":
        # The knight's cell holds the end of the archmage's fireball.
        labels, _ = ndimage.label(cells[2][..., 3] > 0)
        sizes = np.bincount(labels.ravel())
        sizes[0] = 0
        cells[2][labels != sizes.argmax(), 3] = 0
    if name.startswith("monsters_b"):
        # The ghost floats, so the shadow drawn under it has to go.
        ghost = cells[4]
        light = luminance(ghost[..., :3])
        lowest = np.nonzero(ghost[..., 3])[0].max()
        band = np.zeros(light.shape, bool)
        band[lowest - 90:] = True
        ghost[band & (light < 74), 3] = 0
        labels, _ = ndimage.label(ghost[..., 3] > 0)
        sizes = np.bincount(labels.ravel())
        sizes[0] = 0
        ghost[labels != sizes.argmax(), 3] = 0
    if name == "monsters_c":
        # A stray brown crumb beside the minotaur.
        for cell in (cells[2], cells[3]):
            labels, _ = ndimage.label(ndimage.binary_dilation(cell[..., 3] > 0, iterations=4))
            sizes = np.bincount(labels.ravel())
            sizes[0] = 0
            cell[labels != sizes.argmax(), 3] = 0
    return cells


def finish(rgba, scale, colors):
    return trim(reduce_colors(bleed(shrink(trim(rgba), scale)), colors))


def without_scraps(rgba):
    """Drop what hangs in from a neighboring cell: pieces that touch the border."""
    labels, _ = ndimage.label(rgba[..., 3] > 0)
    sizes = np.bincount(labels.ravel())
    sizes[0] = 0
    edge = np.concatenate([labels[:6].ravel(), labels[-6:].ravel(), labels[:, :6].ravel(), labels[:, -6:].ravel()])
    for label in np.unique(edge):
        if label and label != sizes.argmax():
            rgba[labels == label, 3] = 0
    return rgba


def finished_sheet(job):
    raw, name = job
    if name.startswith("bosses"):
        return [finish(cell, BOSS_SCALE, 96) for cell in unit_sheet(raw, name, 2, 2)]
    return [finish(cell, UNIT_SCALE, 64) for cell in unit_sheet(raw, name, 4, 2)]


def cut_relics(raw):
    """A painting showed through behind the second row. Its icons are told from
    it by their outline: fill in from outside until the dark line stops it."""
    image = load(raw, "relics")
    h, w = image.shape[:2]
    cw, ch = w / 6, h / 4
    cells = []
    for index in range(24):
        column, row = index % 6, index // 6
        x0, y0 = int(column * cw), int(row * ch)
        cell = image[y0:int(y0 + ch), x0:int(x0 + cw)].copy()
        back = background(cell, False)
        painted = PAINTED.get(index)
        if painted is None:
            cells.append(without_scraps(cut_out(cell)))
            continue
        mask = np.full(cell.shape[:2], cv2.GC_PR_BGD, np.uint8)
        mask[back] = cv2.GC_BGD
        for shape in painted:
            canvas = np.zeros(cell.shape[:2], np.uint8)
            points = (np.array(shape["points"], np.float32) * [cw / 100, ch / 100]).astype(np.int32)
            cv2.fillPoly(canvas, [points], 1)
            mask[canvas > 0] = {"maybe": cv2.GC_PR_FGD, "sure": cv2.GC_FGD, "hole": cv2.GC_BGD}[shape["as"]]
        outside = np.ones(cell.shape[:2], bool)
        for shape in painted:
            if shape["as"] == "maybe":
                canvas = np.zeros(cell.shape[:2], np.uint8)
                points = (np.array(shape["points"], np.float32) * [cw / 100, ch / 100]).astype(np.int32)
                cv2.fillPoly(canvas, [points], 1)
                outside &= canvas == 0
        mask[outside] = cv2.GC_BGD
        cv2.grabCut(cell.astype(np.uint8)[..., ::-1].copy(), mask, None, np.zeros((1, 65)), np.zeros((1, 65)), 6, cv2.GC_INIT_WITH_MASK)
        solid = (mask == cv2.GC_FGD) | (mask == cv2.GC_PR_FGD)
        solid = ndimage.binary_fill_holes(ndimage.binary_opening(solid, iterations=2)) & ~back
        for shape in painted:
            if shape["as"] == "hole":
                canvas = np.zeros(cell.shape[:2], np.uint8)
                points = (np.array(shape["points"], np.float32) * [cw / 100, ch / 100]).astype(np.int32)
                cv2.fillPoly(canvas, [points], 1)
                solid &= canvas == 0
        labels, _ = ndimage.label(solid)
        sizes = np.bincount(labels.ravel())
        sizes[0] = 0
        solid = sizes[labels] > max(1500, sizes.max() // 12)
        cells.append(np.dstack([cell, solid * 255.0]).astype(np.float32))
    return cells


# Rough outlines, in percent of the cell, of the relics with a painting behind.
PAINTED = json.loads((HERE / "relic_outlines.json").read_text())
PAINTED = {int(key): value for key, value in PAINTED.items()}


def cut_emblems(raw):
    """White shapes, kept as coverage only; the game colors them."""
    image = load(raw, "emblems")
    h, w = image.shape[:2]
    cw, ch = w / 6, h / 4
    cells = []
    for index in range(24):
        x0, y0 = int(index % 6 * cw), int(index // 6 * ch)
        green = image[y0 + 3:int(y0 + ch) - 3, x0 + 3:int(x0 + cw) - 3, 1].copy()
        if index == 13:
            # An open hand under a drop of balm.
            green[: int(ch * 0.58), int(cw * 0.42):int(cw * 0.8)] = 0
            ys, xs = np.mgrid[0:green.shape[0], 0:green.shape[1]]
            cx, cy = cw * 0.6, ch * 0.42
            r = cw * 0.105
            drop = (xs - cx) ** 2 + (ys - cy) ** 2 < r * r
            tip = (ys < cy) & (ys > cy - r * 2.4) & (np.abs(xs - cx) < (ys - (cy - r * 2.4)) * 0.44)
            green[drop | tip] = 255
        alpha = np.clip((green - 60) * 1.6, 0, 255)
        cells.append(np.dstack([np.full((*green.shape, 3), 255.0), alpha]).astype(np.float32))
    return cells


# --- Packing --------------------------------------------------------------------


class Pages:
    """Shelf packing, tallest first, with two clear pixels between pictures."""

    def __init__(self, size=PAGE):
        self.size = size
        self.pages = []

    def pack(self, pictures):
        places = [None] * len(pictures)
        for index in sorted(range(len(pictures)), key=lambda i: -pictures[i].shape[0]):
            h, w = pictures[index].shape[:2]
            places[index] = self.place(w + 2, h + 2)
            page, x, y = places[index]
            self.pages[page]["image"][y + 1:y + 1 + h, x + 1:x + 1 + w] = pictures[index]
            places[index] = (page, x + 1, y + 1, w, h)
        return places

    def place(self, w, h):
        for number, page in enumerate(self.pages):
            for shelf in page["shelves"]:
                if h <= shelf["h"] and shelf["x"] + w <= self.size:
                    x = shelf["x"]
                    shelf["x"] += w
                    return number, x, shelf["y"]
            if page["y"] + h <= self.size:
                page["shelves"].append({"y": page["y"], "h": h, "x": w})
                page["y"] += h
                return number, 0, page["y"] - h
        self.pages.append({"image": np.zeros((self.size, self.size, 4), np.float32), "shelves": [], "y": 0})
        return self.place(w, h)

    def save(self, name):
        files = []
        for number, page in enumerate(self.pages):
            image = bleed_near(page["image"])
            height = page["y"]
            file = f"{name}{number + 1 if len(self.pages) > 1 else ''}.png"
            Image.fromarray(np.clip(image[:height], 0, 255).astype(np.uint8), "RGBA").save(OUT / file, optimize=True)
            files.append((file, self.size, height))
        return files


def bleed_near(rgba):
    """One pixel of color around every picture, still fully transparent."""
    solid = rgba[..., 3] > 0
    ring = ndimage.binary_dilation(solid, iterations=1) & ~solid
    index = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    out = rgba.copy()
    out[ring, :3] = rgba[index[0][ring], index[1][ring], :3]
    return out


def picture(raw, name, size, quality=88, box=None):
    image = Image.open(raw / f"{name}_0.png").convert("RGB")
    if box:
        image = image.crop(box)
    image.resize(size, Image.Resampling.LANCZOS).save(OUT / f"{name}.jpg", quality=quality, optimize=True, subsampling=0)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("raw", type=Path)
    parser.add_argument("--proof", type=Path)
    args = parser.parse_args()
    raw = args.raw
    OUT.mkdir(exist_ok=True)

    names = ["heroes_a", "heroes_b", "heroes_c", "heroes_d", "monsters_a", "monsters_b", "monsters_c", "bosses"]
    jobs = [(raw, name + pose) for name in names for pose in ("", "_attack")]
    with ProcessPoolExecutor() as pool:
        sheets = dict(zip([job[1] for job in jobs], pool.map(finished_sheet, jobs)))
    # The lower half of the last sheet of heroes shows the townspeople.
    folk = sheets["heroes_d"][4:]
    idle, strike = ([figure for name in names for figure in sheets[name + pose][:4 if name == "heroes_d" else 8]]
                    for pose in ("", "_attack"))
    assert len(idle) == len(strike) == 56, (len(idle), len(strike))

    units = Pages()
    figures_all = idle + strike + folk
    places = units.pack(figures_all)
    unit_files = units.save("units")

    icons = Pages()
    item_cells = figures(cut_out(load(raw, "items")), 6, 5)
    small = [fit(finish(cell, 0.2, 48), 72) for cell in item_cells + cut_relics(raw)]
    small += [fit(trim(shrink(cell, 0.19)), 72) for cell in cut_emblems(raw)]
    logo = finish(cut_out(load(raw, "logo"), drop=300), 0.21, 128)
    icon_places = icons.pack(small + [logo])
    icon_files = icons.save("icons")

    for name in ("bg_mine", "bg_crypt", "bg_forge", "bg_map", "bg_title"):
        picture(raw, name, (960, 540), 84)
    picture(raw, "events", (1024, 572), 86)

    write_table(places, figures_all, unit_files, icon_places, icon_files)
    if args.proof:
        proof(figures_all, small + [logo]).save(args.proof)


def fit(rgba, size):
    """Every icon in a square of one size, resting in its middle."""
    h, w = rgba.shape[:2]
    if max(h, w) > size:
        rgba = shrink(rgba, size / max(h, w))[:size, :size]
        h, w = rgba.shape[:2]
    out = np.zeros((size, size, 4), np.float32)
    y, x = (size - h) // 2, (size - w) // 2
    out[y:y + h, x:x + w] = rgba
    return out


def write_table(places, pictures, unit_files, icon_places, icon_files):
    lines = ["// Written by assets/source/build.py. Do not edit.", ""]

    def rows(name, doc, entries):
        lines.extend(["///|", f"/// {doc}", f"let {name} : Array[(Int32, Int32, Int32, Int32, Int32, Int32)] = ["])
        lines.extend(f"  ({', '.join(str(v) for v in entry)})," for entry in entries)
        lines.extend(["]", ""])

    entries = [(*place, round(foot(picture))) for place, picture in zip(places, pictures)]
    rows("idle_places", "Page, x, y, width, height, and where it stands from its left edge.", entries[:56])
    rows("strike_places", "The same for the pose while striking.", entries[56:112])
    rows("folk_places", "Townspeople: the innkeeper, the peddler, the seer and the smith.", entries[112:])
    rows("icon_places", "Items, then relics, then emblems, then the title.", [(*place, 0) for place in icon_places])
    lines.extend(["///|", "/// Files of the pages above: name, width and height.", "let page_files : Array[(String, Int32, Int32)] = ["])
    lines.extend(f'  ("{file}", {w}, {h}),' for file, w, h in unit_files + icon_files)
    lines.extend(["]", ""])
    path = GAME / "sheets_generated.mbt"
    path.write_text("\n".join(lines))
    subprocess.run(["moon", "fmt", "sheets_generated.mbt"], cwd=GAME, check=False)


def proof(units, icons):
    board = Image.new("RGBA", (1800, 2300), (96, 110, 84, 255))
    x = y = tall = 0
    for rgba in units + icons:
        image = Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), "RGBA")
        if x + image.width > board.width:
            x, y, tall = 0, y + tall + 4, 0
        board.alpha_composite(image, (x, y)) if y + image.height < board.height else None
        x += image.width + 4
        tall = max(tall, image.height)
    return board.convert("RGB")


if __name__ == "__main__":
    main()
