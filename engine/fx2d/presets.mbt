///|
/// The nine measured brightness samples span the first to last visible 60 Hz frame.
pub let quick : Pulse = {
  onset_ms: 2000.0 / 60,
  duration_ms: 100,
  sampled_ms: 5000.0 / 60,
  samples: [0.993, 0.997, 0.880, 0.581, 0.465, 0.394, 0.319, 0.220, 0.105],
}

///|
pub let sustained : Pulse = {
  onset_ms: 4000.0 / 60,
  duration_ms: 7000.0 / 60,
  sampled_ms: 100,
  samples: [0.950, 0.969, 0.988, 1.000, 1.000, 0.997, 0.996, 0.996, 0.996],
}

///|
pub let metal_guard : Recipe = {
  layers: [
    {
      brush: Border(stroke=2),
      pulse: quick,
      clock: Presentation,
      color: 0xBCFCFF,
    },
    {
      brush: Sparks(count=7, reach=33, size=3.5),
      pulse: quick,
      clock: Presentation,
      color: 0xFFE6A4,
    },
  ],
}

///|
pub let card_placed : Recipe = {
  layers: [
    {
      brush: Border(stroke=3),
      pulse: sustained,
      clock: Presentation,
      color: 0xF9CF77,
    },
    {
      brush: Flipbook(
        frames=[
          [[0, 0, 0], [0, 255, 0], [0, 0, 0]],
          [[0, 135, 0], [135, 255, 135], [0, 135, 0]],
          [[95, 0, 95], [0, 235, 0], [95, 0, 95]],
        ],
        pixel=3,
      ),
      pulse: sustained,
      clock: Presentation,
      color: 0xFFF2C7,
    },
  ],
}
