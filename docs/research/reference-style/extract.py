"""Measure a premarked action in a gameplay shot. Needs NumPy, ffmpeg and ffprobe."""

import argparse
import json
import subprocess
from pathlib import Path

import numpy as np


def probe(path):
    raw = subprocess.check_output(
        ["ffprobe", "-v", "error", "-show_streams", "-of", "json", str(path)]
    )
    streams = json.loads(raw)["streams"]
    video = next(s for s in streams if s["codec_type"] == "video")
    return video, any(s["codec_type"] == "audio" for s in streams)


def frames(path, start, end, fps, width, height):
    raw = subprocess.check_output(
        [
            "ffmpeg",
            "-v",
            "error",
            "-ss",
            str(start),
            "-i",
            str(path),
            "-t",
            str(end - start),
            "-map",
            "0:v:0",
            "-vf",
            f"fps={fps},scale={width}:{height}",
            "-pix_fmt",
            "rgb24",
            "-f",
            "rawvideo",
            "-",
        ]
    )
    return np.frombuffer(raw, np.uint8).reshape(-1, height, width, 3)


def audio_transient(path, start, end, cue, peak):
    rate, hop = 16000, 160
    raw = subprocess.check_output(
        [
            "ffmpeg",
            "-v",
            "error",
            "-ss",
            str(start),
            "-i",
            str(path),
            "-t",
            str(end - start),
            "-map",
            "0:a:0",
            "-ac",
            "1",
            "-ar",
            str(rate),
            "-f",
            "f32le",
            "-",
        ]
    )
    samples = np.frombuffer(raw, "<f4")
    blocks = samples[: len(samples) // hop * hop].reshape(-1, hop)
    rms = np.sqrt(np.mean(blocks**2, axis=1) + 1e-12)
    diff = np.diff(rms, prepend=rms[:1])
    ts = np.arange(len(diff)) * hop / rate
    pre = diff[ts < cue - start]
    candidates = np.flatnonzero(
        (ts >= cue - start) & (np.abs(start + ts - peak) <= 0.12)
    )
    if len(pre) < 3 or not len(candidates):
        return None
    k = int(candidates[np.argmax(diff[candidates])])
    if diff[k] <= max(0.004, 3 * np.percentile(abs(pre), 90)):
        return None
    return round(float((start + ts[k] - peak) * 1000))


def measure(rgb, fps, idle_count, box):
    h, w = rgb.shape[1:3]
    x0, y0, x1, y1 = [round(v * s) for v, s in zip(box, (w, h, w, h))]
    if x1 <= x0 or y1 <= y0 or not 3 <= idle_count < len(rgb) - 2:
        raise ValueError(
            "Need a nonempty ROI, at least three idle frames and three action frames"
        )
    # Rec.709 luma on decoded, gamma-encoded RGB. No assumption about in-engine light units.
    roi = rgb[:, y0:y1, x0:x1].astype(np.float32) @ np.array(
        [0.2126, 0.7152, 0.0722], np.float32
    )
    baseline = np.median(roi[:idle_count], axis=0)
    residual = roi - baseline
    pre_noise = np.percentile(abs(residual[:idle_count]), 99)
    threshold = max(16.0, pre_noise + 4.0)
    excess = np.maximum(0.0, residual - threshold)
    signal = excess.mean(axis=(1, 2))
    action = signal[idle_count:]
    if action.max() < max(0.2, 4 * signal[:idle_count].max()):
        raise ValueError("Bright change is too weak or ambiguous for this ROI")
    peak = int(np.argmax(action))
    active = np.flatnonzero(action >= 0.1 * action[peak])
    # Choose only the contiguous lobe containing the strongest flash.
    run = next(
        a for a in np.split(active, np.where(np.diff(active) > 1)[0] + 1) if peak in a
    )
    first, last = int(run[0]), int(run[-1])
    censored = last == len(action) - 1
    span = action[first : last + 1] / action[peak]
    shape = np.interp(np.linspace(0, len(span) - 1, 9), np.arange(len(span)), span)
    scene = np.median(rgb[:idle_count:2, ::3, ::3], axis=0) / 255
    scene_luma = scene @ np.array([0.2126, 0.7152, 0.0722])
    scene_chroma = scene.max(axis=2) - scene.min(axis=2)
    ms = lambda f: round(1000 * f / fps)
    return {
        "onset_ms": ms(first),
        "peak_ms": ms(peak),
        "above_half_peak_ms": ms(np.count_nonzero(span >= 0.5)),
        "first_90pct_ms": ms(first + np.flatnonzero(span >= 0.9)[0]),
        "end_ms": None if censored else ms(last + 1),
        "bright_duration_ms": None if censored else ms(last + 1 - first),
        "peak_changed_screen_pct": round(
            float((excess[idle_count + peak] > 0).sum() * 100 / (w * h)), 4
        ),
        "pulse_9": [round(float(v), 3) for v in shape],
        "scene_luma_p10_p50_p90": [
            round(float(v), 3) for v in np.percentile(scene_luma, [10, 50, 90])
        ],
        "scene_median_chroma": round(float(np.median(scene_chroma)), 3),
        "sample_interval_ms": round(1000 / fps, 2),
        "luma_threshold_255": round(float(threshold), 2),
        "hitstop_ms": None,
        "input_recovery_ms": None,
    }


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("clip", type=Path)
    p.add_argument("--spec", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args()
    s = json.loads(a.spec.read_text())
    start, cue, end = map(float, (s["start_s"], s["cue_s"], s["end_s"]))
    box = s["roi_xyxy"]
    if not (0 <= start < cue < end and len(box) == 4 and all(0 <= v <= 1 for v in box)):
        p.error("Invalid time window or normalized ROI")
    video, has_audio = probe(a.clip)
    num, den = map(int, video["avg_frame_rate"].split("/"))
    if num <= 0 or den <= 0:
        p.error("Video has no nominal frame rate")
    fps = min(120, num / den)
    w = min(640, int(video["width"]))
    h = round(w * int(video["height"]) / int(video["width"]))
    result = measure(
        frames(a.clip, start, end, fps, w, h), fps, round((cue - start) * fps), box
    )
    result["audio_track_present"] = has_audio
    result["audio_onset_minus_visual_peak_ms"] = (
        audio_transient(a.clip, start, end, cue, cue + result["peak_ms"] / 1000)
        if has_audio
        else None
    )
    a.out.write_text(
        json.dumps(
            {"study": s, "measured": result},
            indent=2,
            ensure_ascii=False,
            allow_nan=False,
        )
        + "\n"
    )


if __name__ == "__main__":
    main()
