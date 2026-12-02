///|
#derive(ToJson, FromJson)
pub(all) enum Clock {
  Presentation
  Simulation
}

///|
/// Relative to the event. Hold the last sample until the exclusive end.
#derive(ToJson, FromJson)
pub(all) struct Pulse {
  onset_ms : Double
  duration_ms : Double
  sampled_ms : Double
  samples : Array[Double]
}

///|
#derive(ToJson, FromJson)
pub(all) enum Brush {
  Border(stroke~ : Double)
  Sparks(count~ : Int32, reach~ : Double, size~ : Double)
  Flipbook(frames~ : Array[Array[Array[Int32]]], pixel~ : Double)
}

///|
#derive(ToJson, FromJson)
pub(all) struct Layer {
  brush : Brush
  pulse : Pulse
  clock : Clock
  color : Int32
}

///|
#derive(ToJson, FromJson)
pub(all) struct Recipe {
  layers : Array[Layer]
}

///|
/// In destination coordinates. Hosts project world positions or resolve UI bounds.
#derive(FromJson)
pub(all) struct Anchor {
  x : Double
  y : Double
  width : Double
  height : Double
  angle : Double
}

///|
#derive(ToJson)
pub(all) struct Stamp {
  x : Double
  y : Double
  w : Double
  h : Double
  color : Int32
  alpha : Double
}

///|
pub fn Recipe::sample(
  self : Recipe,
  anchor : Anchor,
  presentation_ms~ : Double,
  simulation_ms~ : Double,
  strength~ : Double = 1.0,
) -> Array[Stamp] {
  let out = []
  for layer in self.layers {
    let elapsed = match layer.clock {
      Presentation => presentation_ms
      Simulation => simulation_ms
    }
    let p = layer.pulse
    let age = elapsed - p.onset_ms
    // Compare fixed-tick boundaries consistently when represented in milliseconds.
    if age < -0.000001 ||
      age + 0.000001 >= p.duration_ms ||
      p.samples.is_empty() {
      continue
    }
    let phase = age.max(0.0) / p.duration_ms
    let u = (if p.sampled_ms > 0 {
        (age.max(0.0) / p.sampled_ms).min(1.0)
      } else {
        0.0
      }) *
      (p.samples.length() - 1).to_double()
    let i = u.to_int()
    let next = (i + 1).min(p.samples.length() - 1)
    let alpha = ((
        p.samples[i] + (p.samples[next] - p.samples[i]) * (u - i.to_double())
      ) *
      strength)
      .min(1.0)
      .max(0.0)
    if alpha <= 0 {
      continue
    }
    fn put(
      x : Double,
      y : Double,
      w : Double,
      h : Double,
      opacity : Double,
    ) -> Unit {
      if w > 0 && h > 0 && opacity > 0 {
        out.push({ x, y, w, h, color: layer.color, alpha: alpha * opacity, })
      }
    }
    match layer.brush {
      Border(stroke~) => {
        let w = anchor.width
        let h = anchor.height
        let s = stroke.min(w / 2).min(h / 2)
        if s <= 0 {
          continue
        }
        let x = anchor.x - w / 2
        let y = anchor.y - h / 2
        put(x, y, w, s, 1)
        put(x, y + h - s, w, s, 1)
        put(x, y + s, s, h - 2 * s, 1)
        put(x + w - s, y + s, s, h - 2 * s, 1)
      }
      Sparks(count~, reach~, size~) =>
        for j in 0..<count {
          let fraction = (j.to_double() + 0.5) / count.to_double()
          let direction = anchor.angle + (fraction - 0.5) * @math.PI * 0.88
          let radius = reach *
            (0.24 + phase * 0.76) *
            (if j % 2 == 0 { 1.0 } else { 0.72 })
          let d = size * (1.0 - 0.45 * phase)
          put(
            anchor.x + @math.cos(direction) * radius - d / 2,
            anchor.y + @math.sin(direction) * radius - d / 2,
            d,
            d,
            1,
          )
        }
      Flipbook(frames~, pixel~) => {
        if frames.is_empty() || pixel <= 0 {
          continue
        }
        let frame = frames[(phase * frames.length().to_double() + 0.000000001)
          .to_int()
          .min(frames.length() - 1)]
        for y, row in frame {
          let mut x = 0
          while x < row.length() {
            let mut end = x + 1
            while end < row.length() && row[end] == row[x] {
              end += 1
            }
            put(
              anchor.x + (x.to_double() - row.length().to_double() / 2) * pixel,
              anchor.y +
              (y.to_double() - frame.length().to_double() / 2) * pixel,
              (end - x).to_double() * pixel,
              pixel,
              row[x].max(0).min(255).to_double() / 255,
            )
            x = end
          }
        }
      }
    }
  }
  out
}

///|
pub fn render(stamps : Array[Stamp]) -> @scene.SceneNode {
  @scene.fragment(
    stamps.map(s => {
      @scene.rect(x=s.x, y=s.y, w=s.w, h=s.h, fill=s.color, alpha=s.alpha)
    }),
  )
}
