"""Build the offline A/B viewer from two complete profiles."""

import argparse
import json
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("profiles", type=Path, nargs=2)
parser.add_argument("--out", type=Path, required=True)
args = parser.parse_args()
profiles = [json.loads(path.read_text()) for path in args.profiles]
if any(
    p["measured"]["end_ms"] is None or p["measured"]["end_ms"] > 250 for p in profiles
):
    parser.error(
        "This 250 ms demonstrator needs two complete impulses within its timeline"
    )
template = Path(__file__).with_name("compare.template.html").read_text()
payload = json.dumps(profiles, ensure_ascii=False).replace("<", "\\u003c")
args.out.write_text(template.replace("__PROFILES__", payload))
