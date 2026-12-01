from concurrent.futures import ThreadPoolExecutor
from fractions import Fraction
from pathlib import Path
import json
import shutil
import tempfile
import unittest
from zipfile import ZipFile

from bundle import load
from factories import FRAMES, PULSE, RECIPE, make_pulse
from pipeline import run

HERE = Path(__file__).resolve().parent
EXAMPLE = HERE / "example" / "pipeline.json"


class FactoryContract(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.store = self.root / "objects"

    def test_shared_images_distinct_timing_and_idempotent_parallel_writes(self):
        with ThreadPoolExecutor(max_workers=3) as workers:
            tap, confirm, repeated = workers.map(
                lambda name: run(EXAMPLE, name, self.store), ("tap", "confirm", "tap"))
        self.assertEqual(tap, repeated)
        self.assertEqual(len(list(self.store.glob("*.kasset"))), 5)
        a, b = (load(p, RECIPE).manifest["provenance"]["inputs"] for p in (tap, confirm))
        self.assertEqual(a["images"], b["images"])
        self.assertNotEqual(a["timing"], b["timing"])

    def test_foreign_writer_and_relocation(self):
        glyph = load(run(EXAMPLE, "glyph", self.store))
        # Produce a conforming package independently, with different JSON formatting,
        # provenance, archive order and filename. Identity hashes the exact manifest.
        man = dict(glyph.manifest, provenance={"producer": "artist-export/2", "inputs": {}, "parameters": {}})
        foreign = self.root / "export.zip"
        with ZipFile(foreign, "w") as z:
            for name, data in reversed(list(glyph.files.items())):
                z.writestr(name, data)
            z.writestr("manifest.json", json.dumps(man, indent=2))
        timing = shutil.copyfile(run(EXAMPLE, "quick", self.store), self.root / "timing.zip")
        shutil.rmtree(self.store)
        nodes = {"glyph": {"asset": foreign.name, "kind": FRAMES, "sha256": load(foreign).id},
                 "quick": {"asset": timing.name, "kind": PULSE},
                 "tap": json.loads(EXAMPLE.read_bytes())["nodes"]["tap"]}
        graph = self.root / "portable.json"
        graph.write_text(json.dumps({"format": "kagura.pipeline/1", "nodes": nodes}))
        result = load(run(graph, "tap", self.store))
        self.assertEqual(result.manifest["provenance"]["inputs"]["images"], load(foreign).ref())
        self.assertEqual(result.files["recipe.json"], load(run(EXAMPLE, "tap", self.store)).files["recipe.json"])
        nodes["glyph"]["sha256"] = "0"*64
        graph.write_text(json.dumps({"format": "kagura.pipeline/1", "nodes": nodes}))
        with self.assertRaisesRegex(ValueError, "identity mismatch"):
            run(graph, "tap", self.store)

    def test_payload_corruption_and_wrong_port(self):
        source = load(run(EXAMPLE, "glyph", self.store))
        invalid = self.root / "changed.kasset"
        with ZipFile(invalid, "w") as z:
            z.writestr("manifest.json", source.raw_manifest)
            for key, data in source.files.items():
                z.writestr(key, data+b"x")
        with self.assertRaisesRegex(ValueError, "digest mismatch"):
            load(invalid)
        graph = self.root / "bad.json"
        nodes = json.loads(EXAMPLE.read_bytes())["nodes"]
        nodes["tap"]["inputs"]["timing"] = "glyph"
        graph.write_text(json.dumps({"format": "kagura.pipeline/1", "nodes": nodes}))
        with self.assertRaisesRegex(ValueError, "expected kagura.fx.pulse/1"):
            run(graph, "tap", self.store)

    def test_refuse_unknown_end_and_wrong_recording_rate(self):
        profile = HERE.parents[1] / "docs/research/reference-style/profiles/emberwick.json"
        data = json.loads(profile.read_bytes())
        with self.assertRaisesRegex(ValueError, "sample interval"):
            make_pulse(profile, Fraction(30), self.store)
        data["measured"]["end_ms"] = None
        unknown = self.root / "unknown.json"
        unknown.write_text(json.dumps(data))
        with self.assertRaisesRegex(ValueError, "measured end"):
            make_pulse(unknown, Fraction(60), self.store)


if __name__ == "__main__":
    unittest.main()
