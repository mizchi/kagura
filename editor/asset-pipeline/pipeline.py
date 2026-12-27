"""Run a typed graph or inspect a portable asset without the producing project."""
import argparse
from collections.abc import Callable
from dataclasses import dataclass
from fractions import Fraction
import json
from pathlib import Path
import re
import sys
from zipfile import BadZipFile

from bundle import digest, load, publish, store_asset
from cues import CUES, MARKERS, PCM, bind_cues, import_pcm, motion_markers
from recipe_contract import check_recipe
from factories import FRAMES, PULSE, RECIPE, build_effect, make_frames, make_pulse, make_recipe


@dataclass(frozen=True)
class Factory:
    inputs: dict[str, str]
    output: str
    build: Callable


def import_recipe(root, files, params, out):
    raw = (root / params["file"]).read_bytes()
    check_recipe(json.loads(raw))
    return publish(out, RECIPE, {"recipe.json": raw}, {}, "fx2d-json/1",
                   {"recipe": {"sha256": digest(raw)}}, {})


FACTORIES = {
    "motion-report/1": Factory({}, MARKERS, lambda root, files, p, out:
        motion_markers(root / p["report"], p["clip"], out)),
    "wav-import/1": Factory({}, PCM, lambda root, files, p, out:
        import_pcm(root / p["file"], out)),
    "bind-cues/1": Factory({"markers": MARKERS, "sound": PCM, "effect": RECIPE}, CUES,
        lambda root, files, p, out: bind_cues(files, p["event"], out)),
    "fx2d-json/1": Factory({}, RECIPE, import_recipe),
    "fx2d-builder/1": Factory({}, RECIPE, lambda root, files, p, out:
        build_effect(root / p["file"], out)),
    "reference-profile/1": Factory({}, PULSE, lambda root, files, p, out:
        make_pulse(root / p["profile"], Fraction(p["fps"]), out)),
    "png-sequence/1": Factory({}, FRAMES, lambda root, files, p, out:
        make_frames([root / f for f in p["files"]], out)),
    "fx2d-flipbook/1": Factory({"timing": PULSE, "images": FRAMES}, RECIPE,
        lambda root, files, p, out: make_recipe(files["timing"], files["images"], out,
                                                p["pixel"], p["color"], p["clock"])),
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
            factory = FACTORIES[node["factory"]]
            ports, kind = factory.inputs, factory.output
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
            path = factory.build(root, inputs, node["parameters"], out)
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
