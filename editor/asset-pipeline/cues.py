"""Bind clip-local motion markers to an independently replaceable sound and VFX."""
from decimal import Decimal
from fractions import Fraction
from io import BytesIO
import json
from pathlib import Path
import wave

from bundle import digest, json_bytes, load, publish
from recipe_contract import check_recipe
from factories import RECIPE

MARKERS = "kagura.motion.markers/1"
PCM = "kagura.audio.pcm16/1"
CUES = "kagura.av.cue-track/1"
MICROSECONDS = 1_000_000  # video-motion exports event times to six decimal places


def microseconds(value):
    if type(value) not in (int, Decimal) or not Decimal(value).is_finite() or value < 0:
        raise ValueError("expected nonnegative seconds")
    return round(value * MICROSECONDS)


def check_markers(data):
    end = data["end_us"]
    if type(end) is not int or end < 0 or not isinstance(data["events"], list):
        raise ValueError("invalid clip interval or events")
    previous = 0
    for event in data["events"]:
        tick, name = event["at_us"], event["event"]
        if type(tick) is not int or not previous <= tick <= end or not isinstance(name, str) or not name:
            raise ValueError("invalid or unordered clip-local marker")
        previous = tick


def motion_markers(report_file, clip, out):
    raw = Path(report_file).read_bytes()
    report = json.loads(raw, parse_float=Decimal)
    chosen = [c for c in report["clips"] if c["clip"] == clip]
    if report["status"] != "ok" or len(chosen) != 1:
        raise ValueError(f"expected one usable clip named {clip}")
    selected = chosen[0]
    start, end = (microseconds(selected[key]) for key in ("source_start", "source_end"))
    track = {"end_us": end - start,
             "events": [{"at_us": microseconds(e["time"]), "event": e["type"]}
                        for e in selected["events"]]}
    check_markers(track)
    return publish(out, MARKERS, {"markers.json": json_bytes(track)},
                   {"clip": clip, "source_start_us": start, "contact_status": selected["contact_status"]},
                   "motion-report/1", {"report": {"sha256": digest(raw)}}, {"clip": clip})


def pcm_info(raw):
    try:
        with wave.open(BytesIO(raw), "rb") as wav:
            if wav.getcomptype() != "NONE" or wav.getsampwidth() != 2 or wav.getnchannels() != 1:
                raise ValueError("expected mono PCM16 WAV")
            rate, frames = wav.getframerate(), wav.getnframes()
            if rate <= 0 or frames < 1 or len(wav.readframes(frames)) != 2 * frames:
                raise ValueError("empty or truncated PCM payload")
            return {"rate_hz": rate, "samples": frames}
    except (wave.Error, EOFError) as err:
        raise ValueError("invalid PCM WAV") from err


def import_pcm(file, out):
    raw = Path(file).read_bytes()
    return publish(out, PCM, {"sound.wav": raw}, pcm_info(raw), "wav-import/1",
                   {"wav": {"sha256": digest(raw)}}, {})


def bind_cues(inputs, event, out):
    if not isinstance(event, str) or not event:
        raise ValueError("expected an event name")
    markers = load(inputs["markers"], MARKERS)
    sound = load(inputs["sound"], PCM)
    effect = load(inputs["effect"], RECIPE)
    check_recipe(json.loads(effect.files["recipe.json"]))
    track = json.loads(markers.files["markers.json"])
    check_markers(track)
    if pcm_info(sound.files["sound.wav"]) != sound.manifest["metadata"]:
        raise ValueError("WAV header disagrees with declared audio format")
    track["trigger"] = event
    return publish(out, CUES, {"track.json": json_bytes(track), "sound.wav": sound.files["sound.wav"],
                               "recipe.json": effect.files["recipe.json"]}, {}, "bind-cues/1",
                   {"markers": markers.ref(), "sound": sound.ref(), "effect": effect.ref()},
                   {"event": event})


def cue_positions(track, frame_rate, sample_rate):
    """First output frame/sample at or after each occurrence, without cumulative drift."""
    check_markers(track)
    if frame_rate <= 0 or sample_rate <= 0:
        raise ValueError("invalid output rate")
    positions = []
    for entry in track["events"]:
        if entry["event"] == track["trigger"]:
            t = Fraction(entry["at_us"], MICROSECONDS)
            # Ceiling division keeps a trigger from firing early.
            f, s = t * frame_rate, t * sample_rate
            positions.append((entry["at_us"], -(-f.numerator // f.denominator),
                              -(-s.numerator // s.denominator)))
    return positions
