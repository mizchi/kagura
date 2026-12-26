///|
/// Makes every press reach the game. What is down is looked at once in an
/// update, so a key that goes down and up again between two looks would never be
/// seen. Use one for the keys, one for the mouse buttons and one for the touches,
/// where the window tells of each press.
struct PressLatch {
  mut shown : Array[Int32]
  mut waiting : Array[Int32]
}

///|
pub fn PressLatch::new() -> PressLatch {
  { shown: [], waiting: [], }
}

///|
/// What counts as down in this update. `down` is what is down now, `pressed` what
/// went down since the last call, also when it is up again. A press that was over
/// by now is down for this one call. What was down before and was pressed anew is
/// up for this call and down in the next, so the game sees a second press.
pub fn PressLatch::take(
  self : PressLatch,
  down : Array[Int32],
  pressed : Array[Int32],
) -> Array[Int32] {
  let fresh = [..self.waiting, ..pressed]
  let shown : Array[Int32] = []
  let waiting : Array[Int32] = []
  for code in [..down, ..fresh] {
    let list = if self.shown.contains(code) && fresh.contains(code) {
      waiting
    } else {
      shown
    }
    if !list.contains(code) {
      list.push(code)
    }
  }
  self.shown = shown
  self.waiting = waiting
  shown.copy()
}
