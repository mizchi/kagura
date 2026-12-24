///|
/// An L: a 4 x 4 square without its 2 x 2 corner.
fn dented() -> Array[Vec2] {
  [(0, 0), (4, 0), (4, 2), (2, 2), (2, 4), (0, 4)].map(p => {
    Vec2::new(p.0.to_double(), p.1.to_double())
  })
}

///|
test "area and inside follow the dent" {
  assert_eq(polygon_area(dented()), 12.0)
  assert_eq(polygon_area(dented().rev()), -12.0)
  assert_true(polygon_contains(dented(), Vec2::new(1.0, 3.0)))
  assert_false(polygon_contains(dented(), Vec2::new(3.0, 3.0)))
  assert_false(polygon_contains(dented(), Vec2::new(5.0, 1.0)))
  assert_eq(polygon_area([]), 0.0)
}

///|
test "triangles cover the outline and nothing else" {
  for outline in [dented(), dented().rev()] {
    let indices = triangulate(outline)
    assert_eq(indices.length(), (outline.length() - 2) * 3)
    let mut covered = 0.0
    for i = 0; i < indices.length(); i = i + 3 {
      let triangle = [
        outline[indices[i]],
        outline[indices[i + 1]],
        outline[indices[i + 2]],
      ]
      covered += polygon_area(triangle).abs()
      let middle = triangle[0]
        .add(triangle[1])
        .add(triangle[2])
        .scale(1.0 / 3.0)
      assert_true(polygon_contains(outline, middle))
    }
    assert_eq(covered, 12.0)
  }
  assert_eq(triangulate([Vec2::zero(), Vec2::one()]), [])
}

///|
test "an outline that crosses itself still ends" {
  let bow = [(0, 0), (4, 4), (4, 0), (0, 4), (2, 6)].map(p => {
    Vec2::new(p.0.to_double(), p.1.to_double())
  })
  assert_eq(triangulate(bow).length(), 9)
}

///|
test "segments meet where they cross, ends included" {
  let at = (x : Double, y : Double) => Vec2::new(x, y)
  assert_eq(
    segment_intersection(at(0.0, 0.0), at(4.0, 4.0), at(0.0, 4.0), at(4.0, 0.0)),
    Some(at(2.0, 2.0)),
  )
  assert_eq(
    segment_intersection(at(0.0, 0.0), at(2.0, 0.0), at(2.0, 0.0), at(2.0, 5.0)),
    Some(at(2.0, 0.0)),
  )
  assert_eq(
    segment_intersection(
      at(0.0, 0.0),
      at(2.0, 0.0),
      at(3.0, -1.0),
      at(3.0, 1.0),
    ),
    None,
  )
  assert_eq(
    segment_intersection(at(0.0, 0.0), at(2.0, 0.0), at(0.0, 1.0), at(2.0, 1.0)),
    None,
  )
}

///|
test "an outline without dents is cut into a fan" {
  let ring = (count : Int32, step : Int32) => {
    Array::makei(count, i => {
      let angle = (i * step).to_double() * 2.0 * @math.PI / count.to_double()
      Vec2::new(@math.cos(angle), @math.sin(angle))
    })
  }
  for count in [3, 4, 5, 12, 48] {
    let outline = ring(count, 1)
    let indices = triangulate(outline)
    assert_eq(indices.length(), (count - 2) * 3)
    assert_true(
      Array::makei(count - 2, i => indices[i * 3]) == Array::make(count - 2, 0),
    )
  }
  // A star drawn in one stroke turns one way at every corner, yet is no fan.
  let star = ring(5, 2)
  assert_false(is_convex(star, [0, 1, 2, 3, 4]))
}
