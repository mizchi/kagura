///|
/// One open hall with nobody in it. The player stands in the middle.
fn arena() -> World {
  let world = World::new(1)
  let floor = world.floor()
  floor.monsters.clear()
  floor.loot.clear()
  for y in 1..<(grid.rows - 1) {
    for x in 1..<(grid.columns - 1) {
      floor.cells[grid.cell(x, y)] = Ground
    }
  }
  world.at = grid.cell(20, 12)
  world.look()
  world.events.clear()
  world
}

///|
fn World::enemy(self : World, kind : MonsterKind, dx : Int32) -> Monster {
  let floor = self.floor()
  let monster : Monster = {
    id: 900 + floor.monsters.length(),
    kind,
    pack: 900 + floor.monsters.length(),
    at: self.at + dx,
    hp: kind.stats().hp,
    energy: 0,
    mood: Hunt(9),
    ready: false,
    marked: false,
  }
  floor.monsters.push(monster)
  self.look()
  monster
}

///|
test "every floor can be crossed without opening the closed room" {
  for seed in 1..<=40 {
    let rng = @random.Rng::new(seed)
    for depth in 1..<=depth_count {
      let floor = build(rng, depth)
      let open = floor.distances(floor.start, at => floor.cells[at] != VaultDoor)
      let all = floor.distances(floor.start, _ => true)
      for at in 0..<floor.cells.length() {
        if floor.walkable(at) {
          assert_true(all[at] >= 0)
        }
      }
      if depth < depth_count {
        assert_true(open[floor.down] > 0)
      }
      for loot in floor.loot {
        let shut = floor.vault is Some(room) && room.contains(loot.at)
        assert_eq(open[loot.at] < 0, shut)
      }
    }
  }
}

///|
test "sight works both ways" {
  let floor = build(@random.Rng::new(5), 3)
  let cells = Array::makei(floor.cells.length(), at => at).filter(at => {
    floor.walkable(at)
  })
  for i in 0..<cells.length() {
    for j in 0..<i {
      assert_eq(floor.sees(cells[i], cells[j]), floor.sees(cells[j], cells[i]))
    }
  }
}

///|
test "a raised weapon misses whoever steps away" {
  let world = arena()
  let ogre = world.enemy(Ogre, 1)
  world.wait() |> ignore
  assert_true(ogre.ready)
  assert_true(world.threat(world.at) >= ogre.kind.stats().high)
  assert_true(world.advice() is Dodge(_))
  world.walk(world.at - 1) |> ignore
  assert_eq(world.hp, start_hp)
  assert_false(ogre.ready)
  // Standing still is what gets the player hit.
  let world = arena()
  world.enemy(Ogre, 1) |> ignore
  world.wait() |> ignore
  world.wait() |> ignore
  assert_true(world.hp < start_hp)
}

///|
test "an axe hits everyone beside the player, a spear two in a line" {
  let world = arena()
  world.weapon = { kind: Axe, plus: 0, }
  let left = world.enemy(Skeleton, -1)
  let right = world.enemy(Skeleton, 1)
  world.attack(left) |> ignore
  assert_true(left.hp < 26 && right.hp < 26)
  let world = arena()
  world.weapon = { kind: Spear, plus: 0, }
  let near = world.enemy(Skeleton, 1)
  let far = world.enemy(Skeleton, 2)
  assert_true(world.reaches(far))
  world.attack(far) |> ignore
  assert_true(near.hp < 26 && far.hp < 26)
  let world = arena()
  let far = world.enemy(Skeleton, 2)
  assert_false(world.reaches(far))
}

///|
test "enemies beside the player follow through the stairs, others stay" {
  let world = arena()
  world.floor().cells[world.at] = Down
  let near = world.enemy(Goblin, 1)
  let far = world.enemy(Goblin, 5)
  assert_true(world.take_stairs())
  assert_eq(world.depth, 2)
  assert_true(world.floor().monsters.iter().any(other => other.id == near.id))
  assert_false(world.floor().monsters.iter().any(other => other.id == far.id))
  assert_true(world.floors[0].monsters.iter().any(other => other.id == far.id))
}

///|
test "poison weakens but never kills" {
  let world = arena()
  world.hp = 3
  world.poison = 12
  for _ in 0..<13 {
    world.wait() |> ignore
  }
  assert_eq(world.status, Playing)
  assert_true(world.hp >= 1)
}

///|
test "the forecast of a duel holds for every roll" {
  for seed in 1..<=40 {
    let world = { ..arena(), rng: @random.Rng::new(seed), }
    let goblin = world.enemy(Goblin, 1)
    let duel = world.duel(goblin)
    let mut hits = 0
    while goblin.hp > 0 {
      world.strike(goblin)
      hits += 1
    }
    assert_true(hits >= duel.fewest && hits <= duel.most)
    // One blow fewer than the forecast never ends the game.
    let goblin = world.enemy(Goblin, 1)
    for _ in 1..<duel.blows {
      world.wound(goblin)
    }
    assert_eq(world.status, Playing)
  }
}

///|
test "walking and resting stop as soon as someone awake is seen" {
  for seed in 1..<=30 {
    let world = World::new(seed)
    for _ in 0..<400 {
      if world.foes().length() > 0 {
        let turn = world.turn
        assert_true(world.explore() is Some(Foe(_)))
        assert_true(world.rest() is Some(Foe(_)))
        assert_eq(world.turn, turn)
        break
      }
      let pause = world.explore()
      if world.foes().length() > 0 {
        assert_true(pause is Some(Newcomer(_) | Foe(_)))
      }
      if pause is Some(Explored | Sleeper) {
        break
      }
    }
  }
}

///|
test "a torch that is out heals nobody and the cold ends the game" {
  let world = arena()
  world.torch = 1
  world.hp = 10
  while world.status == Playing {
    world.wait() |> ignore
    assert_true(world.hp <= 10)
  }
  assert_eq(world.cause, Cold)
  assert_eq(world.turn / cold_period, 10)
}

///|
test "an unknown item is named once used, and only for this attempt" {
  let world = arena()
  world.pack.push({ effect: Heal, count: 2, })
  world.hp = 5
  assert_false(world.knows(Heal))
  world.use_item(0) |> ignore
  assert_true(world.knows(Heal))
  assert_true(world.hp >= 5 + start_hp * 7 / 10)
  assert_eq(world.knowledge.seen(Heal), 1)
  world.use_item(0) |> ignore
  assert_eq(world.knowledge.seen(Heal), 1)
  let next = World::new(2, knowledge=world.knowledge)
  assert_false(next.knows(Heal))
  assert_eq(next.knowledge.seen(Heal), 1)
  assert_eq(next.knowledge.attempts, 2)
}

///|
test "facts survive saving, and a broken save starts empty" {
  let world = World::new(3)
  for _ in 0..<800 {
    if world.status == Playing {
      world.act_by(careful) |> ignore
    }
  }
  let known = world.knowledge
  let again = Knowledge::from_text(known.to_text())
  assert_true(known.facts() > 3)
  assert_eq(again.facts(), known.facts())
  assert_eq(again.to_text(), known.to_text())
  for text in ["", "{", "[]", "{\"monsters\":[1,2],\"effects\":\"x\"}"] {
    assert_eq(Knowledge::from_text(text).facts(), 0)
  }
}

///|
test "the guardian starts to run once badly beaten" {
  let world = arena()
  let guardian = world.enemy(Guardian, 1)
  assert_eq(guardian.pace(), 10)
  guardian.hp = 25
  world.hurt(guardian, 10)
  assert_eq(guardian.pace(), 5)
  assert_true(world.events.iter().any(event => event is Enraged(_)))
}

///|
test "a corridor is worth walking to when several enemies come" {
  let world = arena()
  let floor = world.floor()
  // A dead end three cells to the left of the player.
  for at in 0..<floor.cells.length() {
    let (x, y) = grid.place(at)
    if x < 17 && y != 12 {
      floor.cells[at] = Rock
    }
  }
  world.max_hp = 40
  world.hp = 30
  for i in 4..<8 {
    world.enemy(Goblin, i) |> ignore
  }
  world.look()
  let open = world.outlook()
  assert_true(world.lane_near(world.foes()) is Some((_, hope)) && hope > open)
  assert_true(world.advice() is Lane(_, _))
}
