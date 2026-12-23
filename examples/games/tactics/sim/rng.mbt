///|
/// Seeded random numbers. Battles never use them: they only break ties between
/// the computer's equally good moves, so a seed gives one repeatable game.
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
    rng.unit() |> ignore
  }
  rng
}

///|
/// 0.0 up to but not including 1.0.
fn Rng::unit(self : Rng) -> Double {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.state = x
  ((x >> 4) % 16777216U).reinterpret_as_int().to_double() / 16777216.0
}
