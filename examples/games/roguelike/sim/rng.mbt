///|
/// Seeded random numbers, so a dungeon and every roll in it can be replayed.
struct Rng {
  mut state : UInt32
}

///|
fn Rng::new(seed : Int32) -> Rng {
  let rng = { state: seed.reinterpret_as_uint() * 2654435761U + 0x9e3779b9U, }
  if rng.state == 0U {
    rng.state = 1U
  }
  for _ in 0..<4 {
    rng.next() |> ignore
  }
  rng
}

///|
fn Rng::next(self : Rng) -> UInt32 {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.state = x
  x
}

///|
/// 0 to `limit - 1`; 0 when `limit` is 0 or less.
fn Rng::below(self : Rng, limit : Int32) -> Int32 {
  if limit <= 0 {
    return 0
  }
  ((self.next() >> 4) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// `low` to `high`, both included.
fn Rng::range(self : Rng, low : Int32, high : Int32) -> Int32 {
  low + self.below(high - low + 1)
}

///|
fn Rng::percent(self : Rng, chance : Int32) -> Bool {
  self.below(100) < chance
}

///|
fn[T] Rng::pick(self : Rng, items : Array[T]) -> T {
  items[self.below(items.length())]
}

///|
fn[T] Rng::shuffle(self : Rng, items : Array[T]) -> Unit {
  for i = items.length() - 1; i > 0; i = i - 1 {
    let j = self.below(i + 1)
    let held = items[i]
    items[i] = items[j]
    items[j] = held
  }
}
