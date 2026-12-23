///|
/// Seeded xorshift, so one seed gives the same valley on every target.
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
    rng.below(2) |> ignore
  }
  rng
}

///|
/// 0 to `limit - 1`.
fn Rng::below(self : Rng, limit : Int32) -> Int32 {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.state = x
  ((x >> 4) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// True `percent` times out of 100.
fn Rng::chance(self : Rng, percent : Int32) -> Bool {
  self.below(100) < percent
}
