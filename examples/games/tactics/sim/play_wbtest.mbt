///|
/// Who plays Blue in a trial.
priv enum Player {
  /// Looks ahead a turn, as somebody who reads the forecasts would.
  Careful
  /// Moves as well as `Careful` but builds one kind whatever comes.
  Builds(UnitKind)
  Idle
}

///|
fn move_blue(world : World, player : Player) -> Bool {
  let brain = { caution: 0.15, wobble: 8.0, }
  match player {
    Careful => world.think(brain)
    Builds(kind) =>
      if world.army(Blue).iter().any(unit => !unit.done) {
        world.think(brain)
      } else {
        for cell, _ in world.terrain {
          if world.build(kind, cell) {
            return true
          }
        }
        false
      }
    Idle => false
  }
}

///|
/// Battles won out of `2 * seeds`, half of them moving first.
fn wins(map : Int32, player : Player, seeds : Int32) -> Int32 raise {
  let stage = stages[map]
  let mut won = 0
  for first in [Side::Blue, Red] {
    for seed in 1..<=seeds {
      let world = World::new(stage, first~, seed~)
      let mut moves = 0
      while world.winner is None {
        let went = if world.turn == Blue {
          move_blue(world, player)
        } else {
          world.think(stage.foe)
        }
        if !went {
          world.end_turn()
        }
        moves += 1
        assert_true(moves < 1000)
      }
      assert_true(world.round <= stage.limit)
      if world.winner is Some((Blue, _)) {
        won += 1
      }
    }
  }
  won
}

///|
test "careful play wins most battles on every map" {
  assert_true(wins(0, Careful, 20) >= 32)
  assert_true(wins(1, Careful, 20) >= 32)
  assert_true(wins(2, Careful, 20) >= 28)
}

///|
test "doing nothing always loses" {
  for map in 0..<stages.length() {
    assert_eq(wins(map, Idle, 10), 0)
  }
}

///|
test "building one kind only loses more than it wins" {
  assert_true(wins(1, Builds(Infantry), 10) <= 3)
  for kind in unit_kinds {
    assert_true(wins(2, Builds(kind), 20) <= 20)
  }
}

///|
/// Both sides careful, on armies that mirror each other: battles won by
/// whoever moved first, out of `2 * seeds`.
fn first_wins(map : Int32, bonus : Bool, seeds : Int32) -> Int32 {
  let stage = {
    ..stages[map],
    red: turned(
      stages[map].blue,
      stages[map].rows[0].length(),
      stages[map].rows.length(),
    ),
  }
  let mut won = 0
  for first in [Side::Blue, Red] {
    for seed in 1..<=seeds {
      let world = World::new(stage, first~, bonus~, seed~)
      while world.winner is None {
        if !world.think({ caution: 0.15, wobble: 8.0, }) {
          world.end_turn()
        }
      }
      if world.winner is Some((side, _)) && side == first {
        won += 1
      }
    }
  }
  won
}

///|
test "one more infantry makes up for moving second" {
  for map in 1..<3 {
    let (plain, even) = (first_wins(map, false, 20), first_wins(map, true, 20))
    // Out of 40: a clear edge without it, and near a coin toss with it.
    assert_true(plain >= 28)
    assert_true(even >= 14 && even <= 26)
  }
}
