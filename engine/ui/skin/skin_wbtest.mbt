///|
/// The points as pairs.
fn Shape::pairs(self : Shape) -> Array[(Double, Double)] {
  Array::makei(self.points.length() / 2, i => {
    (self.points[i * 2], self.points[i * 2 + 1])
  })
}

///|
/// Twice the area that a shape's triangles cover, overlaps counted.
fn Shape::double_area(self : Shape) -> Double {
  let points = self.pairs()
  let mut sum = 0.0
  for i = 0; i < self.triangles.length(); i = i + 3 {
    let (ax, ay) = points[self.triangles[i]]
    let (bx, by) = points[self.triangles[i + 1]]
    let (cx, cy) = points[self.triangles[i + 2]]
    sum += ((bx - ax) * (cy - ay) - (cx - ax) * (by - ay)).abs()
  }
  sum
}

///|
let corners : Array[Corner] = [
  Square,
  Round(10.0),
  Cut(10.0),
  Notch(6.0),
  Scoop(10.0),
]

///|
fn plain(corner : Corner, strokes : Array[Stroke]) -> Box {
  { corner, strokes, marks: [], shadow: None, }
}

///|
/// Whether two numbers are the same but for rounding.
fn near(a : Double, b : Double) -> Bool {
  (a - b).abs() < 0.01
}

///|
test "the fill covers what the corners leave" {
  let areas = corners.map(corner => {
    let shapes = plain(corner, []).shapes(
      5.0,
      7.0,
      100.0,
      60.0,
      fill=1,
      border=2,
    )
    (shapes[0].double_area() / 2.0).round().to_int()
  })
  // 6000 less 4 corners of: nothing, 100 - 25 pi, 50, 36, 25 pi. The arcs are
  // polygons, so a little less than round.
  debug_inspect(areas, content="[6000, 5911, 5800, 5856, 5689]")
}

///|
test "a line and the fill inside it have the area of the whole box" {
  for corner in corners {
    let outline = Outline::{ x: 0.0, y: 0.0, w: 100.0, h: 60.0, corner, }
    let line = Shape::empty(0, 1.0)
    outline.stroke_into(line, line, Stroke::new(3.0, Border, inset=2.0))
    let ring_area = line.double_area()
    let area = inset => {
      let edge = Shape::empty(0, 1.0)
      let corner = corner.points(inset)
      for index in 0..<4 {
        for i in 0..<(corner.length() / 2) {
          outline.place(edge, index, corner[i * 2], corner[i * 2 + 1])
        }
      }
      let points = edge.pairs()
      // Shoelace: no triangle that overlaps another can hide in it.
      let mut sum = 0.0
      for i, point in points {
        let next = points[(i + 1) % points.length()]
        sum += point.0 * next.1 - next.0 * point.1
      }
      sum
    }
    assert_eq((near(ring_area, area(2.0) - area(5.0)), corner), (true, corner))
  }
}

///|
test "nothing but the shadow leaves the rectangle" {
  let marks : Array[Mark] = [
    Studs(radius=2.0, inset=6.0, tone=Border),
    Gems(radius=3.0, inset=5.0, tone=Border),
    Hazard(height=6.0, inset=2.0, tone=Border),
    Rows(pitch=12.0, inset=2.0, tone=Shade(-0.1)),
  ]
  let strokes = [
    Stroke::bevel(2.0, 0.3),
    Stroke::new(1.0, Border, inset=4.0, line=Dashed(6.0, 4.0)),
    Stroke::new(2.0, Border, inset=3.0, line=Corners(20.0)),
  ]
  for corner in corners {
    for size in [(6.0, 4.0), (22.0, 16.0), (60.0, 22.0), (216.0, 524.0)] {
      let box : Box = { corner, strokes, marks, shadow: None, }
      let shapes = box.shapes(10.0, 20.0, size.0, size.1, fill=1, border=2)
      for shape in shapes {
        for point in shape.pairs() {
          let (x, y) = point
          let inside = x >= 9.99 &&
            y >= 19.99 &&
            x <= 10.01 + size.0 &&
            y <= 20.01 + size.1
          assert_eq((inside, corner, size, point), (true, corner, size, point))
        }
      }
    }
  }
}

///|
test "a bevel splits into a light and a dark half of the same size" {
  for corner in corners {
    let box = plain(corner, [Stroke::bevel(3.0, 0.5)])
    let shapes = box.shapes(0.0, 0.0, 80.0, 40.0, fill=0x808080, border=0)
    assert_eq(shapes.length(), 3)
    assert_eq(shapes[1].color, 0xbfbfbf)
    assert_eq(shapes[2].color, 0x404040)
    assert_true(near(shapes[1].double_area(), shapes[2].double_area()))
  }
}

///|
test "stitches begin and end the same distance from both corners" {
  let outline = Outline::{ x: 0.0, y: 0.0, w: 97.0, h: 41.0, corner: Square, }
  let line = Shape::empty(0, 1.0)
  let stroke = Stroke::new(1.0, Border, inset=4.0, line=Dashed(6.0, 4.0))
  outline.stroke_into(line, line, stroke)
  let top = line.pairs().filter(point => point.1 == 4.0).map(point => point.0)
  assert_eq(top.iter().minimum(), Some(4.0))
  assert_eq(top.iter().maximum(), Some(93.0))
}

///|
test "small boxes keep their outer line and lose the rest" {
  let box : Box = {
    corner: Square,
    strokes: [Stroke::new(2.0, Border), Stroke::new(1.0, Border, inset=4.0)],
    marks: [Studs(radius=2.0, inset=6.0, tone=Border)],
    shadow: None,
  }
  let count = (w : Double, h : Double) => {
    box.shapes(0.0, 0.0, w, h, fill=1, border=2).length()
  }
  assert_eq(count(200.0, 100.0), 4)
  assert_eq(count(200.0, 16.0), 2)
  assert_eq(count(0.0, 16.0), 0)
}

///|
test "contrast follows WCAG" {
  assert_true(near(contrast(0x000000, 0xffffff), 21.0))
  assert_true(near(contrast(0x777777, 0xffffff), 4.48))
  assert_eq(contrast(0x123456, 0x123456), 1.0)
}

///|
test "legible keeps a color that can be read and moves one that cannot" {
  assert_eq(legible(0xffd166, on=0x1a2133), 0xffd166)
  let on_paper = legible(0xffd166, on=0xf3e6c4)
  assert_true(on_paper != 0xffd166)
  assert_true(contrast(on_paper, 0xf3e6c4) >= 4.5)
  // Still yellow rather than gray: red stays above blue.
  assert_true(((on_paper >> 16) & 255) > (on_paper & 255) + 40)
  for on in [0x000000, 0x777777, 0xffffff] {
    assert_true(contrast(legible(on, on~), on) >= 4.5)
  }
}
