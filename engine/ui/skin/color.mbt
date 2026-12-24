///|
/// Blend two `0xRRGGBB` colors; 0 gives `a`, 1 gives `b`.
pub fn mix(a : Int32, b : Int32, amount : Double) -> Int32 {
  let amount = amount.max(0.0).min(1.0)
  let mut color = 0
  for shift in [16, 8, 0] {
    let from = ((a >> shift) & 255).to_double()
    let to = ((b >> shift) & 255).to_double()
    color = color | ((from + (to - from) * amount).to_int() << shift)
  }
  color
}

///|
pub fn lighten(color : Int32, amount : Double) -> Int32 {
  mix(color, 0xffffff, amount)
}

///|
pub fn darken(color : Int32, amount : Double) -> Int32 {
  mix(color, 0x000000, amount)
}

///|
/// Relative luminance as WCAG defines it, 0 for black and 1 for white.
fn luminance(color : Int32) -> Double {
  let channel = shift => {
    let value = ((color >> shift) & 255).to_double() / 255.0
    if value <= 0.04045 {
      value / 12.92
    } else {
      @math.pow((value + 0.055) / 1.055, 2.4)
    }
  }
  0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
}

///|
/// WCAG contrast ratio of two colors, from 1 to 21. Text needs 4.5, or 3 when it
/// is large.
pub fn contrast(a : Int32, b : Int32) -> Double {
  let (a, b) = (luminance(a), luminance(b))
  (a.max(b) + 0.05) / (a.min(b) + 0.05)
}

///|
/// `color`, moved toward black or white only as far as text on `on` needs to
/// reach `ratio`. Lets one accent serve on light and on dark boxes.
pub fn legible(color : Int32, on~ : Int32, ratio~ : Double = 4.5) -> Int32 {
  let end = if contrast(0xffffff, on) >= contrast(0x000000, on) {
    0xffffff
  } else {
    0x000000
  }
  for step in 0..<20 {
    let tried = mix(color, end, step.to_double() / 20.0)
    if contrast(tried, on) >= ratio {
      return tried
    }
  }
  end
}
