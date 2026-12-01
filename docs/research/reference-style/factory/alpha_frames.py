"""Convert small, equal-size RGBA PNG frames to a tintable fx2d Flipbook mask."""
import argparse
import json
from PIL import Image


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
            alpha = im.convert("RGBA").getchannel("A")
            frames.append([list(alpha.crop((0, y, im.width, y+1)).tobytes()) for y in range(im.height)])
    print(json.dumps(frames, separators=(",", ":")))


if __name__ == "__main__":
    main()
