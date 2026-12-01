"""Run a typed graph or inspect a portable asset without the producing project."""
import argparse
from fractions import Fraction
import json
from pathlib import Path
import re
import sys
from zipfile import BadZipFile

from bundle import digest, load, publish, store_asset
from cues import CUES, MARKERS, PCM, bind_cues, import_pcm, motion_markers
from factories import FRAMES, PULSE, RECIPE, make_frames, make_pulse, make_recipe


# Named input ports and one output per factory. Versions are part of the type.
PORTS = {
    "motion-report/1": ({}, MARKERS),
    "wav-import/1": ({}, PCM),
    "bind-cues/1": ({"markers": MARKERS, "sound": PCM, "effect": RECIPE}, CUES),
    "fx2d-json/1": ({}, RECIPE),
    "reference-profile/1": ({}, PULSE),
    "png-sequence/1": ({}, FRAMES),
    "fx2d-flipbook/1": ({"timing": PULSE, "images": FRAMES}, RECIPE),
}


def run(graph_path, target, out):
    graph_path, out = Path(graph_path), Path(out)
    spec = json.loads(graph_path.read_bytes())
    if spec["format"] != "kagura.pipeline/1":
        raise ValueError("unsupported pipeline")
    nodes = spec["nodes"]
    root = graph_path.parent
    built = {}
    visiting = set()

    def visit(name, expected=None):
        if not isinstance(name, str) or not re.fullmatch(r"[A-Za-z0-9_-]+", name) or name not in nodes:
            raise ValueError(f"unknown or invalid node: {name!r}")
        if name in visiting:
            raise ValueError(f"cycle at {name}")
        node = nodes[name]
        external = "asset" in node
        if external:
            if set(node) not in ({"asset", "kind"}, {"asset", "kind", "sha256"}):
                raise ValueError(f"{name}: external node needs asset and kind")
            ports, kind = {}, node["kind"]
        else:
            ports, kind = PORTS[node["factory"]]
        if expected is not None and expected != kind:
            raise ValueError(f"{name}: expected {expected}, got {kind}")
        if name in built:
            return built[name]
        bindings = node.get("inputs", {})
        if set(bindings) != set(ports):
            raise ValueError(f"{name}: expected input ports {list(ports)}")
        visiting.add(name)
        inputs = {port: visit(bindings[port], dtype) for port, dtype in ports.items()}
        if external:
            path = root / node["asset"]
            asset = load(path, kind)
            if "sha256" in node and asset.id != node["sha256"]:
                raise ValueError(f"{name}: external asset identity mismatch")
            # Copy an external input into this run's immutable store. Consumers
            # can open it later even if the producer replaces its original file.
            path = store_asset(out, asset)
        else:
            p = node["parameters"]
            factory = node["factory"]
            if factory == "motion-report/1":
                path = motion_markers(root / p["report"], p["clip"], out)
            elif factory == "wav-import/1":
                path = import_pcm(root / p["file"], out)
            elif factory == "bind-cues/1":
                path = bind_cues(inputs, p["event"], out)
            elif factory == "fx2d-json/1":
                raw = (root / p["file"]).read_bytes()
                if not isinstance(json.loads(raw)["layers"], list):
                    raise ValueError("expected fx2d recipe layers")
                path = publish(out, RECIPE, {"recipe.json": raw}, {}, factory,
                               {"recipe": {"sha256": digest(raw)}}, {})
            elif kind == PULSE:
                path = make_pulse(root / p["profile"], Fraction(p["fps"]), out)
            elif kind == FRAMES:
                path = make_frames([root / f for f in p["files"]], out)
            elif kind == RECIPE:
                path = make_recipe(inputs["timing"], inputs["images"], out, p["pixel"],
                            p["color"], p["clock"])
        visiting.remove(name)
        built[name] = path
        return path

    return visit(target)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    build = sub.add_parser("run")
    build.add_argument("graph", type=Path)
    build.add_argument("target")
    build.add_argument("--out", type=Path, required=True)
    inspect = sub.add_parser("inspect")
    inspect.add_argument("asset", type=Path)
    read = sub.add_parser("read")
    read.add_argument("asset", type=Path)
    read.add_argument("member")
    args = parser.parse_args()
    try:
        if args.action == "run":
            print(run(args.graph, args.target, args.out))
        elif args.action == "inspect":
            asset = load(args.asset)
            print(json.dumps({"id": asset.id, **asset.manifest}, indent=2, ensure_ascii=False))
        else:
            sys.stdout.buffer.write(load(args.asset).files[args.member])
    except (KeyError, OSError, ValueError, TypeError, ZeroDivisionError, BadZipFile) as err:
        parser.exit(2, f"{parser.prog}: {err}\n")


if __name__ == "__main__":
    main()
