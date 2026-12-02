"""Measure 60 Hz fixed-input captures made by capture.mjs."""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from extract import measure


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("captures", type=Path)
    args = parser.parse_args()
    rows = {}
    for directory in sorted(args.captures.iterdir()):
        if not directory.is_dir():
            continue
        rgb = []
        for path in sorted(directory.glob("*.png")):
            with Image.open(path) as im:
                rgb.append(np.array(im.convert("RGB")))
        if len(rgb) != 30:
            raise ValueError(f"{directory}: expected 6 idle + 24 action frames")
        # Keep the same ROI for both timings. Only the tiny 3x3 glyph needs a
        # tighter crop to keep its signal above the extractor's noise floor.
        box = [0.43, 0.40, 0.57, 0.60] if directory.name.endswith("-frames") else [0.19, 0.18, 0.81, 0.82]
        values = measure(np.stack(rgb), 60, 6, box)
        rows[directory.name] = {key: values[key] for key in ("onset_ms", "above_half_peak_ms", "end_ms")}
    print(json.dumps(rows, indent=2))


if __name__ == "__main__":
    main()
