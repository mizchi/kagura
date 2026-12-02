"""Build a standalone A/B viewer with the game recipes sampled by MoonBit."""
import argparse
import json
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    args = parser.parse_args()
    root = HERE.parents[3]
    samples = subprocess.check_output(
        ["moon", "run", str((HERE / "sampler").relative_to(root)), "--target", "js"],
        cwd=root, text=True,
    )
    data = json.dumps(json.loads(samples), separators=(",", ":"))
    page = (HERE / "compare.template.html").read_text().replace("__SAMPLES__", data)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(page)


if __name__ == "__main__":
    main()
