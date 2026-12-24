///|
/// How the four corners of a box are shaped. Sizes are in pixels.
#derive(Eq, Debug)
pub(all) enum Corner {
  Square
  /// Rounded outward, as a button on a phone.
  Round(Double)
  /// Cut off at 45 degrees.
  Cut(Double)
  /// One square step taken out, the pixel-art way to round.
  Notch(Double)
  /// Rounded inward, as on a ticket or an old label.
  Scoop(Double)
}

///|
/// A color given relative to the box it decorates, so that one `Box` serves a
/// button in every color and state.
#derive(Eq, Debug)
pub(all) enum Tone {
  /// The border color.
  Border
  /// The fill color.
  Fill
  /// The fill moved toward white (positive) or black (negative).
  Shade(Double)
  /// Between the fill (0) and the border (1).
  Between(Double)
  /// Always this color.
  Fixed(Int32)
}

///|
/// Which parts of an outline are drawn.
#derive(Eq, Debug)
pub(all) enum Line {
  Solid
  /// Stitches of about this length and gap along the straight parts. They are
  /// stretched to end evenly on both sides.
  Dashed(Double, Double)
  /// Only the corners, with arms of this length.
  Corners(Double)
}

///|
/// One line around a box. Boxes stack as many as they like.
#derive(Eq, Debug)
pub(all) struct Stroke {
  /// Distance from the edge of the box to the outside of the line.
  inset : Double
  width : Double
  line : Line
  /// Color of the top and the left.
  tone : Tone
  /// Color of the bottom and the right. Differs from `tone` in a bevel.
  under : Tone
}

///|
/// A line of one color.
pub fn Stroke::new(
  width : Double,
  tone : Tone,
  inset~ : Double = 0.0,
  line~ : Line = Solid,
) -> Stroke {
  { inset, width, line, tone, under: tone, }
}

///|
/// Light from the top left: `amount` brighter there and darker opposite. A
/// negative amount makes the box look pressed in.
pub fn Stroke::bevel(
  width : Double,
  amount : Double,
  inset~ : Double = 0.0,
) -> Stroke {
  {
    inset,
    width,
    line: Solid,
    tone: Shade(amount),
    under: Shade(0.0 - amount),
  }
}

///|
/// What sits on a box besides its lines. Left out when the box is too small.
#derive(Eq, Debug)
pub(all) enum Mark {
  /// A round stud in each corner: rivets, nails.
  Studs(radius~ : Double, inset~ : Double, tone~ : Tone)
  /// A diamond in each corner.
  Gems(radius~ : Double, inset~ : Double, tone~ : Tone)
  /// Diagonal stripes along the top edge.
  Hazard(height~ : Double, inset~ : Double, tone~ : Tone)
  /// Horizontal rules every `pitch` pixels: planks, note paper.
  Rows(pitch~ : Double, inset~ : Double, tone~ : Tone)
}

///|
/// The same outline once more, behind the box and displaced.
#derive(Eq, Debug)
pub(all) struct Shadow {
  dx : Double
  dy : Double
  color : Int32
  alpha : Double
}

///|
/// The shape and decoration of a panel or a button, without its colors.
#derive(Eq, Debug)
pub(all) struct Box {
  corner : Corner
  strokes : Array[Stroke]
  marks : Array[Mark]
  shadow : Shadow?
}

///|
/// Square corners and one line: the plainest box there is.
pub fn Box::plain(line~ : Double = 2.0) -> Box {
  {
    corner: Square,
    strokes: [Stroke::new(line, Border)],
    marks: [],
    shadow: None,
  }
}

///|
/// Triangles of one color, in the pixels the box was given in.
#derive(Eq, Debug)
pub(all) struct Shape {
  color : Int32
  alpha : Double
  /// Right and down in turn.
  points : Array[Double]
  /// Three numbers of points for each triangle.
  triangles : Array[Int32]
}

///|
/// The color itself, for a box with this fill and border.
pub fn Tone::resolve(self : Tone, fill : Int32, border : Int32) -> Int32 {
  match self {
    Border => border
    Fill => fill
    Shade(amount) =>
      if amount >= 0.0 {
        lighten(fill, amount)
      } else {
        darken(fill, 0.0 - amount)
      }
    Between(amount) => mix(fill, border, amount)
    Fixed(color) => color
  }
}

///|
/// The box as triangles in paint order. It never reaches outside its rectangle,
/// except for the shadow, so the rectangle can stay the hit area.
pub fn Box::shapes(
  self : Box,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  fill~ : Int32,
  border~ : Int32,
  alpha~ : Double = 1.0,
) -> Array[Shape] {
  if w <= 0.0 || h <= 0.0 || alpha <= 0.0 {
    return []
  }
  let shapes : Array[Shape] = []
  let outline = Outline::{ x, y, w, h, corner: self.corner.fitted(w.min(h)), }
  if self.shadow is Some(shadow) {
    let under = { ..outline, x: x + shadow.dx, y: y + shadow.dy, }
    let shape = Shape::empty(shadow.color, alpha * shadow.alpha)
    under.fill_into(shape)
    shapes.push(shape)
  }
  let body = Shape::empty(fill, alpha)
  outline.fill_into(body)
  shapes.push(body)
  // Rules lie on the fill and under the lines, the other marks on top.
  for mark in self.marks {
    if mark is Rows(_) {
      mark.add(shapes, outline, fill, border, alpha)
    }
  }
  for i, stroke in self.strokes {
    // An inner line has to leave room for what the box holds.
    if i > 0 && (stroke.inset + stroke.width) * 4.0 > w.min(h) {
      continue
    }
    let lit = Shape::empty(stroke.tone.resolve(fill, border), alpha)
    let shaded = Shape::empty(stroke.under.resolve(fill, border), alpha)
    if lit.color == shaded.color {
      outline.stroke_into(lit, lit, stroke)
    } else {
      outline.stroke_into(lit, shaded, stroke)
    }
    for shape in [lit, shaded] {
      if shape.triangles.length() > 0 {
        shapes.push(shape)
      }
    }
  }
  for mark in self.marks {
    if !(mark is Rows(_)) {
      mark.add(shapes, outline, fill, border, alpha)
    }
  }
  shapes
}
