"""Render one self-contained cue track offline with the fx2d MoonBit sampler."""
import argparse
from bisect import bisect_right
from fractions import Fraction
from io import BytesIO
import json
import math
from pathlib import Path
import subprocess
import wave

import numpy as np
from PIL import Image, ImageDraw
from bundle import load
from cues import CUES, MICROSECONDS, cue_positions, pcm_info


def starts(mask):
    return np.flatnonzero(mask & ~np.r_[False, mask[:-1]]).tolist()


def mix_pcm(data, positions, length):
    with wave.open(BytesIO(data)) as wav:
        source = np.frombuffer(wav.readframes(wav.getnframes()), dtype="<i2")
    mixed = np.zeros(length, dtype=np.int64)
    for _, _, offset in positions:
        mixed[offset:offset + len(source)] += source
    return mixed.clip(-32768, 32767).astype("<i2")


def render(asset_path, output, fps):
    pack = load(asset_path, CUES)
    track = json.loads(pack.files["track.json"])
    audio = pack.files["sound.wav"]
    info = pcm_info(audio)
    rate = info["rate_hz"]
    positions = cue_positions(track, fps, rate)
    recipe = json.loads(pack.files["recipe.json"])
    life = max((l["pulse"]["onset_ms"] + l["pulse"]["duration_ms"]
                for l in recipe["layers"]), default=0)
    if not math.isfinite(life) or life < 0:
        raise ValueError("expected finite nonnegative effect lifetime")
    life_us = math.ceil(life * 1000)
    end = Fraction(track["end_us"], MICROSECONDS)
    if positions:
        last_us, _, offset = positions[-1]
        end = max(end, Fraction(last_us + life_us, MICROSECONDS),
                  Fraction(offset + info["samples"], rate))
    count = max(1, math.ceil(end * fps) + 1)
    samples = math.ceil(Fraction(count * rate, 1) / fps)
    mixed = mix_pcm(audio, positions, samples)
    output = Path(output)
    output.mkdir(parents=True, exist_ok=True)
    with wave.open(str(output / "mix.wav"), "wb") as wav:
        wav.setparams((1, 2, rate, 0, "NONE", "not compressed"))
        wav.writeframes(mixed.tobytes())

    times = [pos[0] for pos in positions]
    ages = []
    for frame in range(count):
        now = Fraction(frame * MICROSECONDS, 1) / fps
        active = times[bisect_right(times, now-life_us):bisect_right(times, now)]
        ages.append([float((now-t)/1000) for t in active])
    root = Path(__file__).resolve().parents[2]
    anchor = {"x": 0, "y": 0, "width": 14, "height": 8, "angle": -math.pi / 2}
    result = subprocess.run(["moon", "run", "editor/asset-pipeline/sample", "--target", "js"],
                            input=json.dumps({"recipe": recipe, "ages_ms": ages, "anchor": anchor}), cwd=root,
                            text=True, stdout=subprocess.PIPE, check=True)
    frames = json.loads(result.stdout)
    if len(frames) != count:
        raise ValueError("unexpected sampler frame count")
    visibility = []
    size = (480, 224)
    ffmpeg = ["ffmpeg", "-y", "-v", "error", "-f", "rawvideo", "-pixel_format", "rgb24",
              "-video_size", "480x224", "-framerate", str(fps), "-i", "-", "-i", str(output/"mix.wav"),
              "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", "-movflags", "+faststart",
              str(output/"landing.mp4")]
    with subprocess.Popen(ffmpeg, stdin=subprocess.PIPE) as proc:
        try:
            for i, stamps in enumerate(frames):
                im = Image.new("RGB", size, "#152832")
                draw = ImageDraw.Draw(im)
                draw.line((44, 152, 436, 152), fill="#839496", width=2)
                draw.text((24, 18), "LANDING  /  DUST + PCM", fill="#e3d4b2")
                draw.text((24, 41), f"{float(i/fps):.3f} s", fill="#94aeb2")
                # The bead follows the recorded takeoff/apex/landing times.
                # Its height and silhouette are schematic.
                now = Fraction(i * MICROSECONDS, 1) / fps
                last = None
                height = 0
                for event in track["events"]:
                    if event["event"] not in ("takeoff", "apex", "landing"):
                        continue
                    if event["at_us"] > now:
                        if last and (last["event"], event["event"]) in (
                            ("takeoff", "apex"), ("apex", "landing")
                        ):
                            t = float((now-last["at_us"])/(event["at_us"]-last["at_us"]))
                            height = 64 * (1-(1-t)**2 if last["event"] == "takeoff" else 1-t*t)
                        break
                    last = event
                draw.ellipse((232, 134-height, 248, 150-height), fill="#d9eff0")
                before = im.crop((0, 60, 480, 172)).tobytes()
                overlay = ImageDraw.Draw(im, "RGBA")
                for s in stamps:
                    c = s["color"]
                    rgba = (c >> 16, (c >> 8) & 255, c & 255, round(255*s["alpha"]))
                    x, y = 240 + s["x"]*1.65, 151 + s["y"]*1.65
                    overlay.rectangle((x, y, x+s["w"]*1.65, y+s["h"]*1.65), fill=rgba)
                visibility.append(im.crop((0, 60, 480, 172)).tobytes() != before)
                # Peak waveform of the samples belonging to this video frame.
                lo = math.ceil(i * rate / fps)
                hi = math.ceil((i+1) * rate / fps)
                chunk = mixed[lo:hi].astype(np.int32)
                peak = np.max(np.abs(chunk), initial=0)/32768
                draw.text((24, 187), "PCM", fill="#94aeb2")
                draw.rectangle((58, 191, 446, 195), fill="#263e48")
                if peak:
                    draw.rectangle((58, 191, 58+388*peak, 195), fill="#e4b76c")
                proc.stdin.write(im.tobytes())
        finally:
            proc.stdin.close()
        if proc.wait():
            raise RuntimeError("preview encoding failed")

    # Detect actual nonzero PCM onsets after >=10 ms of silence. Adjacent sounds
    # with no quiet gap form one measured onset even when separately scheduled.
    active_samples = np.flatnonzero(mixed)
    pcm_onsets = active_samples[np.diff(active_samples, prepend=-rate) > rate // 100]
    report = {"timebase_fps": str(fps), "audio_rate_hz": rate, "asset_id": pack.id,
              "events": [{"at_us": t, "frame": f, "sample": s} for t, f, s in positions],
              "visible_onset_frames": starts(np.array(visibility)),
              "pcm_onset_samples": pcm_onsets.tolist()}
    (output / "sync.json").write_text(json.dumps(report, indent=2) + "\n")
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("asset", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--fps", type=Fraction, default=Fraction(60))
    args = parser.parse_args()
    render(args.asset, args.out, args.fps)
