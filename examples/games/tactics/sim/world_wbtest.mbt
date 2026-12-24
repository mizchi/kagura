///|
/// A bare field with the given armies, for one rule at a time.
fn field(
  rows : Array[String],
  blue : Array[(UnitKind, Int32, Int32)],
  red : Array[(UnitKind, Int32, Int32)],
) -> World {
  World::new({
    rows,
    blue,
    red,
    extra: None,
    market: [Infantry, Tank],
    funds: 0,
    limit: 5,
    foe: { caution: 0.0, wobble: 0.0, },
  })
}

///|
test "a forecast is exactly what happens, for every pair on every ground" {
  for ground in ["f", "m", "h", "."] {
    for attacker in unit_kinds {
      for target in unit_kinds {
        let near = attacker.stats().near
        let row = if near == 1 { ".." + ground } else { "..." + ground }
        let world = field([row], [(attacker, 1, 0)], [(target, 1 + near, 0)])
        let (a, b) = (world.units[0], world.units[1])
        let forecast = world.forecast(a, 1, b)
        assert_true(world.act(a, 1, Attack(b)))
        assert_eq(full_hp - b.hp, forecast.dealt)
        assert_eq(full_hp - a.hp, forecast.taken)
        assert_eq(b.hp <= 0, forecast.kills)
        if attacker == Cannon || target == Cannon {
          assert_eq(forecast.taken, 0)
        }
      }
    }
  }
}

///|
test "cover comes off the damage and wounds weaken a strike" {
  assert_eq(strike(Infantry, 10, Infantry, 0), 6)
  assert_eq(strike(Infantry, 10, Infantry, Terrain::Forest.cover()), 5)
  assert_eq(strike(Infantry, 10, Infantry, Terrain::Mountain.cover()), 4)
  assert_eq(strike(Infantry, 5, Infantry, 0), 3)
  assert_eq(strike(Infantry, 10, Tank, 2), 0)
}

///|
test "each kind has something it beats and something that beats it" {
  for kind in unit_kinds {
    let gains = unit_kinds.map(other => kind.power(other) - other.power(kind))
    // Cannons lose to nobody face to face: they lose to whoever gets close.
    assert_true(kind == Cannon || gains.iter().any(gain => gain < 0))
    assert_true(gains.iter().any(gain => gain > 0))
  }
}

///|
test "a cannon fires two or three cells away and only from where it stood" {
  let world = field(["......."], [(Cannon, 1, 0)], [
    (Infantry, 2, 0),
    (Infantry, 4, 0),
    (Infantry, 6, 0),
  ])
  let cannon = world.units[0]
  assert_eq(world.targets(cannon, 1).map(unit => unit.cell), [4])
  assert_eq(world.targets(cannon, 0).length(), 0)
  assert_false(world.act(cannon, 0, Attack(world.units[2])))
  assert_eq((cannon.cell, cannon.done), (1, false))
}

///|
test "a capture takes two turns at full strength and restarts when left" {
  let world = field(["..h....r"], [(Infantry, 1, 0)], [(Tank, 6, 0)])
  let unit = world.units[0]
  assert_true(world.act(unit, 2, Capture))
  assert_eq((world.claims[2], world.houses(Blue)), (10, 0))
  world.end_turn()
  world.end_turn()
  assert_true(world.act(unit, 1, Wait))
  assert_eq(world.claims[2], full_claim)
  for _ in 0..<2 {
    world.end_turn()
    world.end_turn()
    assert_true(world.act(unit, 2, Capture))
  }
  assert_eq(world.houses(Blue), 1)
  // The house pays from the next turn on, and mends whoever stands on it.
  unit.hp = 5
  world.end_turn()
  world.end_turn()
  assert_eq((world.gold(Blue), unit.hp), (income, 5 + repair))
}

///|
test "taking the base wins at once, and so does the last enemy falling" {
  let world = field(["B.R"], [(Infantry, 1, 0)], [(Tank, 0, 0)])
  let unit = world.units[0]
  world.claims[2] = 10
  // Moving in would start the work afresh, so begin on it.
  world.ground[1] = -1
  world.ground[2] = unit.id
  unit.cell = 2
  assert_true(world.act(unit, 2, Capture))
  assert_eq(world.winner, Some((Side::Blue, BaseTaken)))
  let world = field(["..."], [(Tank, 0, 0)], [(Infantry, 2, 0)])
  world.units[1].hp = 3
  assert_true(world.act(world.units[0], 1, Attack(world.units[1])))
  assert_eq(world.winner, Some((Side::Blue, Wiped)))
}

///|
test "wheels keep off mountains and nobody crosses a river" {
  let world = field([".m.", "~~~", "..."], [(Tank, 0, 0)], [(Infantry, 0, 2)])
  assert_eq(world.reach(world.units[0]).cells, [0])
  world.end_turn()
  for cell in world.reach(world.units[1]).cells {
    assert_true(cell >= 6)
  }
}

///|
test "a factory needs gold and a free door, and new units wait a turn" {
  let world = field(["b..r"], [(Infantry, 0, 0)], [(Infantry, 3, 0)])
  world.funds[0] = 150
  assert_true(world.build_problem(Infantry, 0) != "")
  assert_true(world.act(world.units[0], 1, Wait))
  assert_true(world.build_problem(Tank, 0) != "")
  assert_true(world.build_problem(Cannon, 0) != "")
  assert_true(world.build(Infantry, 0))
  assert_eq(world.gold(Blue), 50)
  assert_true(world.unit_at(0) is Some(unit) && unit.done)
}

///|
test "when time runs out houses count first, then strength, and a tie is lost" {
  let world = field(["ch.d"], [(Infantry, 2, 0)], [(Infantry, 3, 0)])
  for _ in 0..<5 {
    assert_true(world.winner is None)
    world.end_turn()
    world.end_turn()
  }
  assert_eq(world.winner, Some((Side::Red, Strength)))
  world.units[1].hp = 4
  assert_eq(world.judge(), (Side::Blue, Strength))
  world.owners[1] = Some(Red)
  assert_eq(world.judge(), (Side::Red, Houses))
}

///|
test "maps are the same from both sides" {
  for stage in stages[1:] {
    let world = World::new(stage)
    let last = world.terrain.length() - 1
    for cell, ground in world.terrain {
      assert_eq(ground, world.terrain[last - cell])
      assert_eq(
        world.owners[cell].map(side => side.other()),
        world.owners[last - cell],
      )
    }
    guard stage.extra is Some((blue, red)) else { fail("no extra infantry") }
    assert_eq(
      world.grid.cell(blue.0, blue.1),
      last - world.grid.cell(red.0, red.1),
    )
  }
}
