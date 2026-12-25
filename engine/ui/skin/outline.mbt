///|
/// The edge of a box before any color.
priv struct Outline {
  x : Double
  y : Double
  w : Double
  h : Double
  corner : Corner
}

///|
let arc_steps : Int32 = 6

///|
/// A corner that leaves something of a box whose shorter side is `side`.
fn Corner::fitted(self : Corner, side : Double) -> Corner {
  match self {
    Square => Square
    Round(size) => Round(size.min(side / 2.0))
    Cut(size) => Cut(size.min(side / 3.0))
    Notch(size) => Notch(size.min(side / 4.0).floor())
    Scoop(size) => Scoop(size.min(side / 3.0))
  }
}

///|
/// Cosine and sine of the points of a quarter circle, from 0 to 90 degrees.
let quarter : FixedArray[(Double, Double)] = FixedArray::makei(arc_steps + 1, i => {
  let turn = i.to_double() / arc_steps.to_double() * @math.PI / 2.0
  (@math.cos(turn), @math.sin(turn))
})

///|
/// The top left corner of the outline moved `inset` inward, from the left edge
/// to the top edge, as distances from the corner of the box: right and down in
/// turn. Boxes are drawn every frame, so nothing here makes an object per point.
///
/// For one corner the number of points does not depend on `inset`, so two
/// outlines can be joined point by point into a line.
fn Corner::points(self : Corner, inset : Double) -> Array[Double] {
  match self {
    Square => [inset, inset]
    Round(size) => {
      let radius = (size - inset).max(0.0)
      let center = inset + radius
      let points = Array(capacity=quarter.length() * 2)
      for turn in quarter {
        points.push(center - turn.0 * radius)
        points.push(center - turn.1 * radius)
      }
      points
    }
    Cut(size) => {
      let far = (size + inset * (2.0.sqrt() - 1.0)).max(inset)
      [inset, far, far, inset]
    }
    Notch(size) => {
      let far = size + inset
      [inset, far, far, far, far, inset]
    }
    Scoop(size) => {
      let radius = size + inset
      let points = Array(capacity=quarter.length() * 2)
      let edge = if radius > 0.0 { @math.asin(inset / radius) } else { 0.0 }
      for i in 0..<quarter.length() {
        let turn = edge +
          (@math.PI / 2.0 - edge * 2.0) *
          (1.0 - i.to_double() / arc_steps.to_double())
        points.push(@math.cos(turn) * radius)
        points.push(@math.sin(turn) * radius)
      }
      points
    }
  }
}

///|
/// Add a point to `shape`, given as in the top left corner and turned into the
/// same point of corner `index`, counted clockwise.
fn Outline::place(
  self : Outline,
  shape : Shape,
  index : Int32,
  u : Double,
  v : Double,
) -> Unit {
  match index {
    0 => shape.point(self.x + u, self.y + v)
    1 => shape.point(self.x + self.w - v, self.y + u)
    2 => shape.point(self.x + self.w - u, self.y + self.h - v)
    _ => shape.point(self.x + v, self.y + self.h - u)
  }
}

///|
fn Shape::empty(color : Int32, alpha : Double) -> Shape {
  { color, alpha, points: [], triangles: [], }
}

///|
fn Shape::point(self : Shape, x : Double, y : Double) -> Unit {
  self.points.push(x)
  self.points.push(y)
}

///|
fn Shape::triangle(self : Shape, a : Int32, b : Int32, c : Int32) -> Unit {
  self.triangles.push(a)
  self.triangles.push(b)
  self.triangles.push(c)
}

///|
/// Join the last four points.
fn Shape::quad(self : Shape) -> Unit {
  let base = self.points.length() / 2 - 4
  self.triangle(base, base + 1, base + 2)
  self.triangle(base, base + 2, base + 3)
}

///|
fn Shape::rect(
  self : Shape,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  self.point(x, y)
  self.point(x + w, y)
  self.point(x + w, y + h)
  self.point(x, y + h)
  self.quad()
}

///|
/// Every corner shape can be seen whole from the middle of the box, so a fan
/// from there fills the concave ones too.
fn Outline::fill_into(self : Outline, shape : Shape) -> Unit {
  if self.corner is Square {
    shape.rect(self.x, self.y, self.w, self.h)
    return
  }
  let base = shape.points.length() / 2
  shape.point(self.x + self.w / 2.0, self.y + self.h / 2.0)
  let corner = self.corner.points(0.0)
  let steps = corner.length() / 2
  for index in 0..<4 {
    for i in 0..<steps {
      self.place(shape, index, corner[i * 2], corner[i * 2 + 1])
    }
  }
  let count = steps * 4
  for i in 0..<count {
    shape.triangle(base, base + 1 + i, base + 1 + (i + 1) % count)
  }
}

///|
/// Add a line around the box: its top left half to `lit`, the rest to `shaded`.
fn Outline::stroke_into(
  self : Outline,
  lit : Shape,
  shaded : Shape,
  stroke : Stroke,
) -> Unit {
  let outer = self.corner.points(stroke.inset)
  let inner = self.corner.points(stroke.inset + stroke.width)
  let last = outer.length() / 2 - 1
  let (end_u, end_v) = (outer[last * 2], outer[last * 2 + 1])
  for index in 0..<4 {
    for i in 0..<last {
      // Corners 1 and 3 belong to both halves and change color in their middle.
      let shape = if index == 0 ||
        (index == 1 && i * 2 < last) ||
        (index == 3 && i * 2 >= last) {
        lit
      } else {
        shaded
      }
      self.place(shape, index, outer[i * 2], outer[i * 2 + 1])
      self.place(shape, index, outer[i * 2 + 2], outer[i * 2 + 3])
      self.place(shape, index, inner[i * 2 + 2], inner[i * 2 + 3])
      self.place(shape, index, inner[i * 2], inner[i * 2 + 1])
      shape.quad()
    }
    // The straight part up to the next corner.
    let shape = if index == 0 || index == 3 { lit } else { shaded }
    match stroke.line {
      Solid => {
        let next = (index + 1) % 4
        self.place(shape, index, end_u, end_v)
        self.place(shape, next, outer[0], outer[1])
        self.place(shape, next, inner[0], inner[1])
        self.place(shape, index, inner[last * 2], inner[last * 2 + 1])
        shape.quad()
      }
      // A square corner has no parts of its own, so the dashes begin in it.
      Dashed(on, off) => self.dashes(shape, index, end_u, stroke, on, off)
      Corners(arm) => self.arms(shape, index, end_u, stroke, arm)
    }
  }
}

///|
/// A piece of the edge after corner `index`, from `start` to `end` along it.
fn Outline::piece(
  self : Outline,
  shape : Shape,
  index : Int32,
  start : Double,
  end : Double,
  stroke : Stroke,
) -> Unit {
  let near = stroke.inset
  let far = near + stroke.width
  self.place(shape, index, start, near)
  self.place(shape, index, end, near)
  self.place(shape, index, end, far)
  self.place(shape, index, start, far)
  shape.quad()
}

///|
/// Length of the edge after corner `index`.
fn Outline::edge(self : Outline, index : Int32) -> Double {
  if index % 2 == 0 {
    self.w
  } else {
    self.h
  }
}

///|
fn Outline::dashes(
  self : Outline,
  shape : Shape,
  index : Int32,
  from : Double,
  stroke : Stroke,
  on : Double,
  off : Double,
) -> Unit {
  let length = self.edge(index) - from * 2.0
  let count = ((length + off) / (on + off)).floor().to_int().max(1)
  // What is left over goes into the gaps, whole pixels at a time.
  let pitch = if count > 1 {
    (length - on) / (count - 1).to_double()
  } else {
    0.0
  }
  for i in 0..<count {
    let start = (from + pitch * i.to_double()).round()
    self.piece(shape, index, start, (start + on).min(from + length), stroke)
  }
}

///|
fn Outline::arms(
  self : Outline,
  shape : Shape,
  index : Int32,
  from : Double,
  stroke : Stroke,
  arm : Double,
) -> Unit {
  let length = self.edge(index)
  let reach = (from + arm).min(length / 2.0)
  self.piece(shape, index, from, reach, stroke)
  self.piece(shape, index, length - reach, length - from, stroke)
}

///|
fn Mark::add(
  self : Mark,
  shapes : Array[Shape],
  outline : Outline,
  fill : Int32,
  border : Int32,
  alpha : Double,
) -> Unit {
  let { x, y, w, h, .. } = outline
  let shape = (tone : Tone) => Shape::empty(tone.resolve(fill, border), alpha)
  let corners = inset => {
    [
      (x + inset, y + inset),
      (x + w - inset, y + inset),
      (x + w - inset, y + h - inset),
      (x + inset, y + h - inset),
    ]
  }
  match self {
    Studs(radius~, inset~, tone~) | Gems(radius~, inset~, tone~) => {
      if (inset + radius) * 4.0 > w.min(h) {
        return
      }
      let sides = if self is Gems(_) { 4 } else { 8 }
      let shape = shape(tone)
      for corner in corners(inset) {
        let base = shape.points.length() / 2
        shape.point(corner.0, corner.1)
        for i in 0..<sides {
          let turn = i.to_double() / sides.to_double() * @math.PI * 2.0
          shape.point(
            corner.0 + @math.cos(turn) * radius,
            corner.1 + @math.sin(turn) * radius,
          )
          shape.triangle(base, base + 1 + i, base + 1 + (i + 1) % sides)
        }
      }
      shapes.push(shape)
    }
    Hazard(height~, inset~, tone~) => {
      if h < height * 8.0 {
        return
      }
      let shape = shape(tone)
      // A stripe leans over one height and is as wide as the gap after it.
      let pitch = height * 2.0
      let start = inset.max(outline.corner.points(inset)[1])
      let room = w - start * 2.0
      let count = (room / pitch).floor().to_int()
      let margin = ((room - count.to_double() * pitch) / 2.0).floor()
      for i in 0..<count {
        let left = x + start + margin + i.to_double() * pitch
        shape.point(left + height, y + inset)
        shape.point(left + pitch, y + inset)
        shape.point(left + height, y + inset + height)
        shape.point(left, y + inset + height)
        shape.quad()
      }
      shapes.push(shape)
    }
    Rows(pitch~, inset~, tone~) => {
      let shape = shape(tone)
      let mut at = pitch
      while at < h - inset - 2.0 {
        shape.rect(x + inset, y + at, w - inset * 2.0, 1.0)
        at += pitch
      }
      if shape.triangles.length() > 0 {
        shapes.push(shape)
      }
    }
  }
}
