///|
/// Seeded random numbers, so a run can be replayed from its seed.
priv struct Rng {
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
/// 0 to `limit - 1`.
fn Rng::below(self : Rng, limit : Int32) -> Int32 {
  ((self.next() >> 4) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// Index drawn in proportion to its weight.
fn Rng::weighted(self : Rng, weights : Array[Int32]) -> Int32 {
  let mut roll = self.below(weights.fold(init=0, (sum, w) => sum + w))
  for index, weight in weights {
    if roll < weight {
      return index
    }
    roll -= weight
  }
  weights.length() - 1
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
