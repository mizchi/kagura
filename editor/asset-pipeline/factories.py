"""Adapters for the reference-style extractor, PNG producers, and Kagura fx2d."""
from fractions import Fraction
from io import BytesIO
import json
from pathlib import Path
import subprocess
from PIL import Image
from recipe_contract import number
from alpha_frames import alpha_rows
from bundle import digest, json_bytes, load, publish

PULSE = "kagura.fx.pulse/1"
FRAMES = "kagura.image.rgba-sequence/1"
RECIPE = "kagura.fx2d.recipe/1"


def build_effect(path, out):
    raw = Path(path).read_bytes()
    compiled = subprocess.run(
        ["moon", "run", "editor/asset-pipeline/builder/cli", "--target", "js", "--quiet"],
        cwd=Path(__file__).resolve().parents[2], input=raw, capture_output=True)
    if compiled.returncode:
        raise ValueError(f"fx2d-builder: {compiled.stderr.decode(errors='replace').strip()}")
    recipe = compiled.stdout.strip()
    return publish(out, RECIPE, {"recipe.json": recipe}, {}, "fx2d-builder/1",
                   {"project": {"sha256": digest(raw)}}, {})


def make_pulse(profile_path, fps, out):
    raw = Path(profile_path).read_bytes()
    profile = json.loads(raw)
    m = profile["measured"]
    if fps <= 0:
        raise ValueError("fps must be positive")
    step = Fraction(1000, 1) / fps
    if not number(m["sample_interval_ms"]) or abs(float(step) - m["sample_interval_ms"]) > 0.006:
        raise ValueError("fps conflicts with the measured sample interval (rounded to 0.01 ms)")
    if m["end_ms"] is None or m["bright_duration_ms"] is None:
        raise ValueError("a pulse needs a measured end")
    def tick(ms):
        if not number(ms) or ms < 0:
            raise ValueError("invalid measured time")
        return round(Fraction(str(ms)) / step)
    length = tick(m["bright_duration_ms"])
    start = tick(m["onset_ms"])
    if length < 1 or tick(m["end_ms"]) != start + length:
        raise ValueError("inconsistent measured duration")
    payload = {"rate": [fps.numerator, fps.denominator], "onset": start,
               "duration": length, "span": length-1, "samples": m["pulse_9"]}
    decode_pulse(payload)
    return publish(out, PULSE, {"pulse.json": json_bytes(payload)}, {}, "reference-profile/1",
                   {"profile": {"sha256": digest(raw), "source": profile["study"]["source"]}},
                   {"fps": str(fps)})


def decode_pulse(p):
    n, d = p["rate"]
    if not all(type(i) is int for i in (n, d, p["onset"], p["duration"], p["span"])):
        raise ValueError("rate and ticks must be integers")
    if min(n, d, p["duration"]) < 1 or p["onset"] < 0 or not 0 <= p["span"] < p["duration"]:
        raise ValueError("invalid pulse timebase or interval")
    if not isinstance(p["samples"], list) or not p["samples"] or not all(
        number(s) and 0 <= s <= 1 for s in p["samples"]
    ):
        raise ValueError("expected normalized intensity samples")
    return {"onset_ms": p["onset"]*1000*d/n, "duration_ms": p["duration"]*1000*d/n,
            "sampled_ms": p["span"]*1000*d/n, "samples": p["samples"]}


def open_png(raw):
    im = Image.open(BytesIO(raw))
    if im.format != "PNG" or raw[24:26] != bytes([8, 6]) or im.is_animated:
        raise ValueError("expected single-frame 8-bit RGBA PNG")
    im.load()
    return im


def make_frames(paths, out):
    if not paths:
        raise ValueError("frame sequence is empty")
    files, sources, size = {}, [], None
    for i, path in enumerate(map(Path, paths)):
        raw = path.read_bytes()
        with open_png(raw) as im:
            if size and size != im.size:
                raise ValueError("frame sizes differ")
            size = im.size
        files[f"frames/{i:06d}.png"] = raw
        sources.append({"name": path.name, "sha256": digest(raw)})
    return publish(out, FRAMES, files, {"width": size[0], "height": size[1]},
                   "png-sequence/1", {"frames": sources}, {})


def make_recipe(pulse_path, frames_path, out, pixel, color, clock):
    pulse = load(pulse_path, PULSE)
    frames = load(frames_path, FRAMES)
    if not number(pixel) or pixel <= 0 or type(color) is not int or not 0 <= color <= 0xFFFFFF:
        raise ValueError("expected positive pixel size and 24-bit RGB")
    if clock not in ("Presentation", "Simulation"):
        raise ValueError("unknown fx2d clock")
    if list(pulse.files) != ["pulse.json"] or not frames.files:
        raise ValueError("missing or unexpected typed payload")
    timing = decode_pulse(json.loads(pulse.files["pulse.json"]))
    meta = frames.manifest["metadata"]
    masks = []
    for index, (name, data) in enumerate(frames.files.items()):
        if name != f"frames/{index:06d}.png":
            raise ValueError("frames must be numbered from zero in manifest order")
        with open_png(data) as im:
            if im.size != (meta["width"], meta["height"]):
                raise ValueError("PNG size differs from manifest")
            masks.append(alpha_rows(im))
    layer = {"pulse": timing, "clock": clock, "color": color,
             "brush": ["Flipbook", {"frames": masks, "pixel": pixel}]}
    return publish(out, RECIPE, {"recipe.json": json_bytes({"layers": [layer]})},
                   {}, "fx2d-flipbook/1", {"timing": pulse.ref(), "images": frames.ref()},
                   {"pixel": pixel, "color": color, "clock": clock})
