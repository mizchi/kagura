///|
/// Twice the signed area of the triangle `a`, `b`, `c`: which side of the line
/// from `a` to `b` the point `c` is on.
fn side(a : Vec2, b : Vec2, c : Vec2) -> Double {
  b.sub(a).cross(c.sub(a))
}

///|
/// The signed area inside a closed outline: positive when it turns from +x
/// towards +y, which is clockwise on a screen whose y grows downward.
pub fn polygon_area(points : Array[Vec2]) -> Double {
  let mut twice = 0.0
  for i, point in points {
    twice += point.cross(points[(i + 1) % points.length()])
  }
  twice / 2.0
}

///|
/// Whether a point is inside a closed outline of any shape. For an outline that
/// crosses itself, the parts wound around an even number of times are outside.
pub fn polygon_contains(points : Array[Vec2], point : Vec2) -> Bool {
  let mut inside = false
  for i, a in points {
    let b = points[(i + 1) % points.length()]
    if (a.y > point.y) != (b.y > point.y) &&
      point.x < a.x + (point.y - a.y) / (b.y - a.y) * (b.x - a.x) {
      inside = !inside
    }
  }
  inside
}

///|
/// Where the segment from `a` to `b` meets the one from `c` to `d`, ends
/// included. None when they miss each other or are parallel.
pub fn segment_intersection(a : Vec2, b : Vec2, c : Vec2, d : Vec2) -> Vec2? {
  let (ab, cd) = (b.sub(a), d.sub(c))
  let turn = ab.cross(cd)
  if turn == 0.0 {
    return None
  }
  let t = c.sub(a).cross(cd) / turn
  let u = c.sub(a).cross(ab) / turn
  if t >= 0.0 && t <= 1.0 && u >= 0.0 && u <= 1.0 {
    Some(a.add(ab.scale(t)))
  } else {
    None
  }
}

///|
/// Cut a closed outline that does not cross itself into triangles, three indices
/// each. Dents are fine, and so is either winding.
pub fn triangulate(points : Array[Vec2]) -> Array[Int32] {
  let left = Array::makei(points.length(), i => i)
  if polygon_area(points) < 0.0 {
    left.rev_in_place()
  }
  let indices : Array[Int32] = []
  if is_convex(points, left) {
    for i in 1..<(left.length() - 1) {
      indices.push(left[0])
      indices.push(left[i])
      indices.push(left[i + 1])
    }
    return indices
  }
  while left.length() > 3 {
    // An outline that does cross itself may have no ear left; cut any corner
    // then, since a wrong triangle is better than an endless loop.
    let ear = ear_at(points, left).unwrap_or(0)
    push_corner(indices, left, ear)
    left.remove(ear) |> ignore
  }
  if left.length() == 3 {
    push_corner(indices, left, 1)
  }
  indices
}

///|
/// Whether the outline turns the same way at every corner, and only once around:
/// a star drawn in one stroke turns the same way too, but twice around.
fn is_convex(points : Array[Vec2], left : Array[Int32]) -> Bool {
  let n = left.length()
  let mut turns_in_x = 0
  let mut before = 0.0
  for i in 0..<n {
    let (ia, ib, ic) = corner(left, i)
    if side(points[ia], points[ib], points[ic]) < 0.0 {
      return false
    }
    let dx = points[ic].x - points[ib].x
    if dx != 0.0 {
      if dx * before < 0.0 {
        turns_in_x += 1
      }
      before = dx
    }
  }
  turns_in_x <= 2
}

///|
fn corner(left : Array[Int32], i : Int32) -> (Int32, Int32, Int32) {
  let n = left.length()
  (left[(i + n - 1) % n], left[i], left[(i + 1) % n])
}

///|
fn push_corner(indices : Array[Int32], left : Array[Int32], i : Int32) -> Unit {
  let (a, b, c) = corner(left, i)
  indices.push(a)
  indices.push(b)
  indices.push(c)
}

///|
/// A corner that can be cut off without cutting through the outline.
fn ear_at(points : Array[Vec2], left : Array[Int32]) -> Int32? {
  for i in 0..<left.length() {
    let (ia, ib, ic) = corner(left, i)
    let (a, b, c) = (points[ia], points[ib], points[ic])
    if side(a, b, c) <= 0.0 {
      continue
    }
    let blocked = left
      .iter()
      .any(j => {
        let p = points[j]
        j != ia &&
        j != ib &&
        j != ic &&
        side(a, b, p) >= 0.0 &&
        side(b, c, p) >= 0.0 &&
        side(c, a, p) >= 0.0
      })
    if !blocked {
      return Some(i)
    }
  }
  None
}
