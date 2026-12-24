///|
/// Run until the road is empty or the game ends.
fn World::finish_wave(self : World) -> Unit {
  while self.fighting() && self.status == Playing {
    self.step()
  }
}

///|
/// Spend everything on `plan` in order: a negative x means "upgrade tower n".
priv enum Buy {
  Build(TowerKind, Int32, Int32)
  Up(Int32)
}

///|
fn World::follow(self : World, plan : Array[Buy], next : Int32) -> Int32 {
  let mut next = next
  while next < plan.length() {
    let done = match plan[next] {
      Build(kind, x, y) => self.build(kind, x, y)
      Up(index) =>
        index < self.towers.length() && self.upgrade(self.towers[index])
    }
    if !done {
      break
    }
    next += 1
  }
  next
}

///|
/// Play all waves: buy between waves only, throw a boulder at the leader when
/// it is past the last corner.
fn play(world : World, plan : Array[Buy], boulders~ : Bool = true) -> Unit {
  let mut next = 0
  while world.status == Playing {
    next = world.follow(plan, next)
    world.call_wave() |> ignore
    while world.fighting() && world.status == Playing {
      world.step()
      next = world.follow(plan, next)
      if boulders && world.boulders > 0 {
        for enemy in world.enemies {
          if enemy.walked > road_length - 6.0 {
            let (x, y) = enemy.position()
            world.drop_boulder(x, y) |> ignore
            break
          }
        }
      }
    }
  }
}

///|
/// Towers where the road folds back, one of each kind early, then upgrades.
fn sensible() -> Array[Buy] {
  [
    Build(Bow, 10, 2),
    Build(Bow, 4, 2),
    Build(Bow, 4, 3),
    Build(Cannon, 10, 3),
    Build(Frost, 5, 3),
    Up(0),
    Build(Cannon, 4, 5),
    Up(3),
    Up(2),
    Up(5),
    Up(4),
    Up(3),
    Build(Bow, 5, 6),
    Up(5),
    Up(0),
    Up(2),
    Up(6),
    Build(Cannon, 9, 6),
    Up(7),
    Up(7),
    Up(4),
    Up(6),
    Up(1),
    Up(1),
    Build(Frost, 7, 6),
    Build(Cannon, 11, 6),
    Up(9),
    Up(9),
  ]
}

///|
/// Cannons for everything, with frost to hold enemies under them.
fn heavy() -> Array[Buy] {
  [
    Build(Bow, 10, 2),
    Build(Bow, 4, 3),
    Build(Cannon, 10, 3),
    Build(Cannon, 4, 5),
    Build(Frost, 5, 3),
    Up(2),
    Up(3),
    Build(Frost, 9, 3),
    Build(Cannon, 5, 5),
    Up(2),
    Up(3),
    Up(4),
    Up(5),
    Build(Cannon, 9, 2),
    Up(6),
    Up(7),
    Up(6),
    Up(7),
    Up(4),
    Up(5),
    Build(Cannon, 8, 6),
    Up(8),
    Up(8),
  ]
}

///|
/// Only one kind of tower, evenly spread and upgraded.
fn only(kind : TowerKind) -> Array[Buy] {
  let plan : Array[Buy] = []
  let sites = [
    (10, 2),
    (4, 3),
    (4, 5),
    (9, 3),
    (5, 2),
    (5, 6),
    (9, 6),
    (7, 2),
    (7, 6),
  ]
  for i, site in sites {
    plan.push(Build(kind, site.0, site.1))
    if i >= 2 {
      plan.push(Up(i - 2))
    }
  }
  for i in 0..<sites.length() {
    plan.push(Up(i))
  }
  plan
}

///|
test "mixed towers win; one kind alone does not" {
  for plan in [sensible(), heavy()] {
    let world = World::new()
    play(world, plan)
    assert_eq(world.status, Won)
  }
  for plan in [only(Bow), only(Cannon), []] {
    let world = World::new()
    play(world, plan)
    assert_eq(world.status, Lost)
  }
}

///|
/// Paying only for kills lets one bad wave
/// decide the next one.
test "relief lets an undefended first wave be recovered from" {
  let waves_seen = [KillBounty, ConstructionCredit].map(income => {
    let world = World::new(income~)
    // The cannon is locked at first, so this plan waits through wave 1.
    play(
      world,
      [Build(Cannon, 10, 2), Build(Bow, 4, 3), Build(Bow, 5, 3), ..heavy()],
      boulders=false,
    )
    world.wave
  })
  assert_true(waves_seen[0] == 2 && waves_seen[1] >= 5)
}

///|
test "relief fills one shortage and is never gold" {
  let world = World::new()
  world.call_wave() |> ignore
  world.finish_wave()
  assert_eq(world.relief, relief_amount)
  world.gold = 45
  assert_true(world.build(Bow, 10, 2))
  assert_eq(world.gold, 0)
  assert_eq(world.relief, 0)
  // Unneeded relief stays unspent and lapses with the next clean wave.
  world.relief = relief_amount
  world.gold = 60
  assert_true(world.build(Bow, 4, 2))
  assert_eq(world.gold, 10)
  assert_eq(world.relief, relief_amount)
}

///|
test "towers stand on free ground only" {
  let world = World::new()
  assert_false(world.build(Bow, 5, 1))
  assert_false(world.build(Bow, -1, 0))
  assert_false(world.build(Cannon, 5, 2))
  assert_true(world.build(Bow, 5, 2))
  assert_false(world.build(Bow, 5, 2))
  assert_eq(world.gold, 60)
}

///|
test "towers shoot the enemy nearest the castle unless one is focused" {
  let world = World::new()
  assert_true(world.build(Bow, 5, 2))
  fn enemy(id : Int32, walked : Double) -> Enemy {
    { id, wave: 1, kind: Goblin, max_hp: 26, hp: 26, walked, chilled: 0, }
  }

  world.enemies.push(enemy(0, 5.0))
  world.enemies.push(enemy(1, 7.0))
  assert_eq(world.target(world.towers[0]).unwrap().id, 1)
  world.focus = 0
  assert_eq(world.target(world.towers[0]).unwrap().id, 0)
}

///|
test "armor blunts arrows but not boulders" {
  let world = World::new()
  let knight = {
    id: 0,
    wave: 1,
    kind: Knight,
    max_hp: 100,
    hp: 100,
    walked: 6.0,
    chilled: 0,
  }
  world.enemies.push(knight)
  world.hurt(knight, 7, pierce=false)
  assert_eq(knight.hp, 99)
  let (x, y) = knight.position()
  assert_true(world.drop_boulder(x, y))
  assert_eq(knight.hp, 44)
  assert_false(world.drop_boulder(x, y))
}

///|
test "the road is one unbroken line of cells to the castle" {
  let mut road = 0
  for row in 0..<grid.rows {
    for column in 0..<grid.columns {
      if is_road(column, row) {
        road += 1
      }
    }
  }
  // The first and last half cells are outside the counted centers.
  assert_eq(road_length.to_int(), road)
  assert_eq(road_point(road_length), (14.5, 7.5))
}
