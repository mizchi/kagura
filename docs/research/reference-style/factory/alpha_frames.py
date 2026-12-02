"""Compatibility entry point for the original research command."""
from pathlib import Path
import runpy


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[4]
    runpy.run_path(str(root / "editor/asset-pipeline/alpha_frames.py"), run_name="__main__")
