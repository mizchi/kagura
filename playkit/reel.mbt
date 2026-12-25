///|
/// Things to show one after another, each for a while: the moves a turn made,
/// or lines of a dialog. The rules change at once and the screen catches up, so
/// wait for `is_empty` before taking the next input.
struct Reel[T] {
  items : Array[(T, Int32)]
  mut shown : Int32
}

///|
pub fn[T] Reel::new() -> Reel[T] {
  { items: [], shown: 0, }
}

///|
/// Show `item` for `steps` steps after everything added before.
pub fn[T] Reel::add(self : Reel[T], item : T, steps : Int32) -> Unit {
  self.items.push((item, steps.max(1)))
}

///|
/// Call once each step. Returns the item whose time ended just now: the moment
/// for its sound and its burst.
pub fn[T] Reel::step(self : Reel[T]) -> T? {
  if self.items.is_empty() {
    return None
  }
  self.shown += 1
  if self.shown < self.items[0].1 {
    return None
  }
  self.shown = 0
  Some(self.items.remove(0).0)
}

///|
/// The item to draw now, and how far through its time it is, from 0 to 1.
pub fn[T] Reel::now(self : Reel[T]) -> (T, Double)? {
  if self.items is [(item, steps), ..] {
    Some((item, self.shown.to_double() / steps.to_double()))
  } else {
    None
  }
}

///|
pub fn[T] Reel::is_empty(self : Reel[T]) -> Bool {
  self.items.is_empty()
}

///|
pub fn[T] Reel::clear(self : Reel[T]) -> Unit {
  self.items.clear()
  self.shown = 0
}
