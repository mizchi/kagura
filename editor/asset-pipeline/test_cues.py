from fractions import Fraction
from io import BytesIO
import json
from pathlib import Path
import shutil
import tempfile
import unittest
import wave

from bundle import load
from cues import CUES, MARKERS, cue_positions, motion_markers, pcm_info
from pipeline import run

EXAMPLE = Path(__file__).resolve().parent / "example" / "landing"


class CueTrackContract(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def test_motion_origin_terminal_marker_and_pose_only_clip(self):
        source = json.loads((EXAMPLE/"report.json").read_bytes())
        clip = source["clips"][0]
        clip.update(source_start=12, source_end=14.96)
        path = self.root / "report.json"
        path.write_text(json.dumps(source))
        data = load(motion_markers(path, "motion-01", self.root), MARKERS)
        track = json.loads(data.files["markers.json"])
        track["trigger"] = "landing"
        self.assertEqual(data.manifest["metadata"]["source_start_us"], 12000000)
        self.assertEqual([pos[1] for pos in cue_positions(track, Fraction(60), 48000)],
                         [24, 56, 84, 111, 142, 178])
        self.assertEqual(track["events"][-1]["at_us"], track["end_us"])
        clip.update(contact_status="unstable_floor_pose_only", events=[])
        path.write_text(json.dumps(source))
        empty = load(motion_markers(path, "motion-01", self.root))
        self.assertEqual(json.loads(empty.files["markers.json"])["events"], [])
        with self.assertRaisesRegex(ValueError, "one usable clip"):
            motion_markers(path, "missing", self.root)

    def test_import_checks_layers_before_publishing(self):
        work = self.root / "example"
        shutil.copytree(EXAMPLE, work)
        graph = work / "pipeline.json"
        source = work / "dust.json"
        layer = json.loads(source.read_bytes())["layers"][0]
        objects = self.root / "objects"
        for patch in (None, {"pulse": {}}, {"clock": "Wall"},
                      {"brush": ["Flipbook", {"frames": [[["x"]]], "pixel": 2}]}):
            with self.subTest(patch=patch):
                source.write_text(json.dumps({"layers": [{} if patch is None else layer | patch]}))
                with self.assertRaisesRegex(ValueError, "layer 0"):
                    run(graph, "dust", objects)
                self.assertEqual(list(objects.glob("*.kasset")), [])
        source.write_text(json.dumps({"layers": [layer, layer | {
            "clock": ["Simulation"], "brush": ["Border", {"stroke": 1}]}]}))
        self.assertEqual(load(run(graph, "dust", objects)).files["recipe.json"], source.read_bytes())

    def test_fractional_rates_zero_and_coincident_events(self):
        positions = cue_positions({"trigger": "landing", "end_us": 1000001,
                                   "events": [{"event": "landing", "at_us": t}
                                              for t in [0, 1000001, 1000001]]},
                                  Fraction(60000,1001), 44100)
        self.assertEqual(positions, [(0,0,0), (1000001,60,44101), (1000001,60,44101)])

    def test_sound_swap_keeps_marker_and_visual_identity(self):
        work = self.root/"example"
        shutil.copytree(EXAMPLE,work)
        graph = work/"pipeline.json"
        old = load(run(graph,"landing",self.root),CUES)
        with wave.open(str(work/"thud.wav"),"wb") as w:
            w.setparams((1,2,44100,0,"NONE","not compressed"))
            w.writeframes(b"\x20\x00"*100)
        new = load(run(graph,"landing",self.root),CUES)
        self.assertNotEqual(old.id,new.id)
        self.assertEqual(old.files["track.json"], new.files["track.json"])
        for port in ("effect","markers"):
            self.assertEqual(old.manifest["provenance"]["inputs"][port],
                             new.manifest["provenance"]["inputs"][port])
        self.assertEqual(pcm_info(new.files["sound.wav"]), {"samples":100,"rate_hz":44100})

    def test_reject_reversed_markers_and_stereo(self):
        with self.assertRaisesRegex(ValueError,"unordered"):
            cue_positions({"trigger":"landing", "end_us":20, "events":[
                {"event":"landing","at_us":19}, {"event":"apex","at_us":5}]},60,48000)
        buf = BytesIO()
        with wave.open(buf,"wb") as w:
            w.setparams((2,2,48000,0,"NONE","not compressed"))
            w.writeframes(b"\x00"*4)
        with self.assertRaisesRegex(ValueError,"mono PCM16"):
            pcm_info(buf.getvalue())
