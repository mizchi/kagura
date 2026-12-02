"""Convert small, equal-size RGBA PNG frames to a tintable fx2d Flipbook mask."""
import argparse
import json
from PIL import Image


def alpha_rows(image):
    """Return rows in top-to-bottom order, including palette transparency."""
    rgba = image if image.mode == "RGBA" else image.convert("RGBA")
    alpha = rgba.getchannel("A").tobytes()
    return [list(alpha[i:i + image.width]) for i in range(0, len(alpha), image.width)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("frames", nargs="+", help="PNGs in playback order")
    args = parser.parse_args()
    frames = []
    size = None
    for path in args.frames:
        with Image.open(path) as im:
            if im.format != "PNG" or ("A" not in im.getbands() and "transparency" not in im.info):
                parser.error(f"{path} needs PNG transparency")
            if size and size != im.size:
                parser.error(f"{path} has a different frame size")
            size = im.size
            frames.append(alpha_rows(im))
    print(json.dumps(frames, separators=(",", ":")))


if __name__ == "__main__":
    main()
