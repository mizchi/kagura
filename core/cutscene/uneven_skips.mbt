///|
/// For a test of a game: play a scene to its end, then again for each tick it
/// took, skipping it there. The result names each tick after which `state` was
/// not the same, with that state; a game wants none.
///
/// `start` makes a new game in which the scene plays. `step` is one tick of that
/// game with the keys of a player who turns the pages. `state` is what has to be
/// the same, which leaves out what goes on by itself, such as a clock.
pub fn[V, G] uneven_skips(
  start : () -> G raise,
  director~ : (G) -> Director[V],
  step~ : (G, Int32) -> Unit,
  state~ : (G) -> String,
  limit~ : Int32 = 3600,
) -> Array[(Int32, String)] raise {
  let play = (skip_at : Int32) => {
    let game = start()
    let director = director(game)
    let mut ticks = 0
    while director.is_playing() {
      if ticks == skip_at {
        // Within a step, like a player: the game goes on in the same one, as it
        // does when the scene ends by itself.
        director.leaving = true
      }
      if ticks >= limit {
        fail("the scene still plays after \{limit} ticks")
      }
      step(game, ticks)
      ticks += 1
    }
    let late = director.overdue()
    if !late.is_empty() {
      fail("ran out of time: \{late.join(", ")}")
    }
    (ticks, state(game))
  }
  let (length, whole) = play(-1)
  let uneven : Array[(Int32, String)] = []
  for skip_at in 0..<length {
    let state = play(skip_at).1
    if state != whole {
      uneven.push((skip_at, state))
    }
  }
  uneven
}
