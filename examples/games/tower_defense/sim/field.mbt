///|
pub let columns : Int32 = 15

///|
pub let rows : Int32 = 9

///|
/// The road, as the cells where it turns. It enters from the left edge and
/// leaves through the castle on the right edge.
pub let corners : Array[(Int32, Int32)] = [
  (-1, 1),
  (11, 1),
  (11, 4),
  (3, 4),
  (3, 7),
  (14, 7),
]

///|
/// Length of the road in cells.
pub let road_length : Double = {
  let mut sum = 0.0
  for i in 1..<corners.length() {
    let (a, b) = (corners[i - 1], corners[i])
    sum += ((a.0 - b.0).abs() + (a.1 - b.1).abs()).to_double()
  }
  sum
}

///|
/// Center of the road after walking `distance` cells.
pub fn road_point(distance : Double) -> (Double, Double) {
  let mut left = distance
  for i in 1..<corners.length() {
    let (a, b) = (corners[i - 1], corners[i])
    let (dx, dy) = (b.0 - a.0, b.1 - a.1)
    let length = (dx.abs() + dy.abs()).to_double()
    if left <= length || i == corners.length() - 1 {
      let part = left.min(length) / length
      return (
        a.0.to_double() + 0.5 + dx.to_double() * part,
        a.1.to_double() + 0.5 + dy.to_double() * part,
      )
    }
    left -= length
  }
  (0.0, 0.0)
}

///|
pub fn is_road(column : Int32, row : Int32) -> Bool {
  for i in 1..<corners.length() {
    let (a, b) = (corners[i - 1], corners[i])
    if column >= a.0.min(b.0) &&
      column <= a.0.max(b.0) &&
      row >= a.1.min(b.1) &&
      row <= a.1.max(b.1) {
      return true
    }
  }
  false
}

///|
pub fn inside(column : Int32, row : Int32) -> Bool {
  column >= 0 && column < columns && row >= 0 && row < rows
}

///|
fn distance(a : (Double, Double), b : (Double, Double)) -> Double {
  let (dx, dy) = (a.0 - b.0, a.1 - b.1)
  (dx * dx + dy * dy).sqrt()
}
