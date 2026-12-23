///|
/// Seeded xorshift, so a test can replay what a player saw.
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
/// `low` up to but not including `high`.
fn Rng::between(self : Rng, low : Double, high : Double) -> Double {
  low + (high - low) * self.below(1 << 24).to_double() / (1 << 24).to_double()
}
