///|
/// Rasterize in a fixed 96px square. Draw overlapping tips by maximum coverage
/// so the apparent weight of a stroke is independent of the number of dabs.
priv struct Mask {
  rows : Array[Array[Int32]]
  x : Double
  y : Double
  cos : Double
  sin : Double
  width : Double
  fade : Double
}

///|
fn Mask::dot(self : Mask, x : Double, y : Double, radius : Double) -> Unit {
  let cx = self.x + self.cos * x - self.sin * y
  let cy = self.y + self.sin * x + self.cos * y
  let r = (radius * self.width).max(0.32)
  let reach = r + 2.0
  for j in (cy - reach).to_int().max(0)..<(cy + reach + 1).to_int().min(96) {
    let row = self.rows[j]
    let dy = j.to_double() + 0.5 - cy
    for i in (cx - reach).to_int().max(0)..<(cx + reach + 1).to_int().min(96) {
      let dx = i.to_double() + 0.5 - cx
      let d = (dx * dx + dy * dy).sqrt() - r
      let coverage = (0.6 - d).max(0.08 * (2 - d)).min(1.0)
      let alpha = (coverage * self.fade * 15 + 0.5).to_int() * 17
      row[i] = row[i].max(alpha)
    }
  }
}

///|
fn Mask::line(
  self : Mask,
  x : Double,
  y : Double,
  end_x : Double,
  end_y : Double,
  width : Double,
  tip~ : Double = 0.1,
) -> Unit {
  let dx = end_x - x
  let dy = end_y - y
  let n = ((dx * dx + dy * dy).sqrt() * 2).to_int() + 1
  for i in 0..<=n {
    let f = i.to_double() / n.to_double()
    self.dot(x + f * dx, y + f * dy, width + f * (tip - width))
  }
}

///|
fn Mask::ring(self : Mask, radius : Double, width : Double) -> Unit {
  for i in 0..<360 {
    let a = i.to_double() * @math.PI / 180
    self.dot(radius * @math.cos(a), radius * @math.sin(a), width)
  }
}

///|
/// Flipbook centers each row independently on X, and the whole frame on Y.
/// Trim symmetrically on each axis to preserve the anchor, including gaps.
fn Mask::trim(self : Mask) -> Array[Array[Int32]] {
  let mut my = 47
  for y, row in self.rows {
    let mut mx = 0
    while mx < 48 && row[mx] == 0 && row[95 - mx] == 0 {
      mx += 1
    }
    if mx < 48 {
      my = my.min(y).min(95 - y)
    }
    self.rows[y] = row[mx:96 - mx].to_owned()
  }
  self.rows[my:96 - my].to_owned()
}

///|
fn mask(c : Cell, seed : Int32, frame : Int32) -> Array[Array[Int32]] {
  let t = (frame.to_double() + 0.5) / c.frames.to_double()
  let ease = 1.0 - (1.0 - t) * (1.0 - t)
  let angle = c.angle.to_double() * @math.PI / 180
  let scale = c.scale.to_double() / 100
  let m : Mask = {
    rows: Array::makei(96, _ => Array::make(96, 0)),
    x: 48 + c.x.to_double(),
    y: 48 + c.y.to_double(),
    cos: @math.cos(angle) * scale,
    sin: @math.sin(angle) * scale,
    width: scale * c.weight.to_double() / 100,
    fade: ((1.0 - t) * 2.4).min(1.0),
  }
  let rng = @random.Rng::new(seed)
  match c.kind {
    Slash => {
      let curve = rng.between(11, 22)
      let head = (t * 5 + 0.22).min(1.0)
      let tail = ((t - 0.32) * 1.45).max(0.0)
      for i in 0..<=180 {
        let u = i.to_double() / 180
        let f = tail + (head - tail) * u
        let y = curve * (4 * (f - 0.5) * (f - 0.5) - 0.26) + 9 * t
        let width = @math.sin(u * @math.PI) * (1.5 + 4 * u) * (1.0 - t)
        m.dot(88 * f - 44, y, width)
        if u > 0.33 {
          m.dot(84 * f - 42, y - 7 * (1.0 - t), width * 0.18)
        }
      }
    }
    Rays =>
      for i in 0..<29 {
        let a = (i.to_double() + rng.unit()) * @math.PI * 2 / 29
        let x = @math.cos(a)
        let y = @math.sin(a)
        let r = rng.between(24, 48) * (0.25 + 0.75 * ease)
        let s = r * (1 - rng.between(0.18, 0.78) * (1.0 - t))
        m.line(s * x, s * y, r * x, r * y, rng.between(0.45, 1.8) * (1.0 - t))
      }
    Ring => m.ring(5 + 39 * ease, 2.1 * (1.0 - t))
    Cloud =>
      for i in 0..<16 {
        let a = (i.to_double() + rng.unit()) * @math.PI * 2 / 16
        let r = rng.between(13, 31) * ease
        let x = r * @math.cos(a)
        let y = r * @math.sin(a) - 12 * t
        let size = rng.between(6, 15) * @math.sin((t * 0.94 + 0.06) * @math.PI)
        m.dot(x, y, size)
        m.dot(1.45 * x, 1.3 * y, size * 0.46)
      }
    Bolt => {
      let noise = @random.Rng::new(seed + frame / 3)
      let mut x = noise.between(-12, 12)
      let mut y = -45.0
      for i in 1..<=9 {
        let next_x = if i == 9 { 0.0 } else { noise.between(-11, 11) }
        let next_y = y + 7
        m.line(x, y, next_x, next_y, 1.8, tip=1)
        if i % 3 == 2 {
          let end = if x > 0 { 1.0 } else { -1.0 }
          m.line(x, y, x + 15 * end, y + 6, 0.8)
          m.line(x + 15 * end, y + 6, x + 24 * end, y + 20, 0.6)
        }
        x = next_x
        y = next_y
      }
    }
    Star => {
      let size = @math.sin((t * 0.82 + 0.18) * @math.PI)
      for i in 0..<8 {
        let a = i.to_double() * @math.PI / 4
        let r = (if i % 2 == 0 { 42.0 } else { 19.0 }) * size
        let x = @math.cos(a) * r
        let y = @math.sin(a) * r
        m.line(0, 0, x * 0.28, y * 0.28, 10 * size, tip=2 * size)
        m.line(0, 0, x, y, 2.8 * size)
      }
    }
    Seal => {
      let r = 36.0 * (0.35 + 0.65 * (4.0 * t).min(1.0))
      m.ring(r, 0.9)
      m.ring(r * 0.82, 0.44)
      for i in 0..<12 {
        let a = (i.to_double() / 6 + t * 0.75) * @math.PI
        let b = a + @math.PI * 2 / 3
        let x = @math.cos(a) * r
        let y = @math.sin(a) * r
        if i % 2 == 0 {
          m.line(x, y, @math.cos(b) * r, @math.sin(b) * r, 0.55, tip=0.55)
        }
        m.dot(x, y, 1.7)
        m.line(x * 1.09, y * 1.09, x * 1.21, y * 1.21, 0.75)
      }
    }
  }
  m.trim()
}
