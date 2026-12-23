///|
/// How an automatic player deviates from the game's own advice.
priv struct Habit {
  /// Uses what the hint bar suggests in a fight.
  heeds : Bool
  /// Tests unknown items when nothing is around.
  tests : Bool
  /// Uses items at all.
  uses : Bool
  explores : Bool
}

///|
priv struct Tally {
  mut wins : Int32
  mut turns : Int32
  /// Deaths that no warning came before.
  mut sudden : Int32
  mut stuck : Int32
}

///|
/// One decision. Returns false when nothing could be done.
fn World::act_by(self : World, habit : Habit) -> Bool {
  while self.perks > 0 {
    let perk : Perk = match self.level % 3 {
      0 => Strength
      1 => if self.breath < 1 { Breath } else { Vigor }
      _ => Vigor
    }
    self.choose(perk) |> ignore
  }
  let foes = self.foes()
  let advice = if foes.length() > 0 && !habit.heeds {
    self.stand(foes)
  } else {
    self.advice()
  }
  match advice {
    Fight(foe) =>
      if self.reaches(foe) {
        self.attack(foe)
      } else {
        self.close_in(foe.at)
      }
    Dodge(to) => self.walk(to)
    Hold => self.wait()
    Lane(to, _) | Flee(to, _) => self.close_in(to)
    Outwalk(to) => self.walk(to)
    UseStairs => self.take_stairs()
    Use(slot, _) | Gamble(slot) =>
      if habit.uses {
        self.use_item(slot)
      } else {
        match foes.iter().find_first(foe => self.reaches(foe)) {
          Some(foe) => self.attack(foe)
          None => self.wait()
        }
      }
    Try(slot) =>
      if habit.tests {
        self.use_item(slot)
      } else {
        self.go_on(habit)
      }
    Rest => self.rest() is None || self.wait()
    Swap => self.swap_weapon()
    Onward(to) if self.floor().cells[to] == Light => self.close_in(to)
    Explore | Vault(_) | Onward(_) => self.go_on(habit)
  }
}

///|
fn World::go_on(self : World, habit : Habit) -> Bool {
  let floor = self.floor()

  let leave = !habit.explores ||
    (self.torch <= 150 && self.depth < depth_count) ||
    self.torch == 0
  if leave && floor.down >= 0 && self.steps_to(floor.down) is Some(far) {
    return if far == 0 { self.take_stairs() } else { self.close_in(floor.down) }
  }
  let before = self.acts
  match self.explore() {
    Some(Explored | Sleeper | NoWay) => {
      if floor.down < 0 || !floor.known[floor.down] {
        let before = self.acts
        self.explore(bold=true) |> ignore
        if self.acts > before {
          return true
        }
        // The only way on leads through someone asleep.
        for monster in floor.monsters {
          if monster.marked && monster.mood is Asleep {
            return if self.reaches(monster) {
              self.attack(monster)
            } else {
              self.close_in(monster.at)
            }
          }
        }
      }
      if floor.down >= 0 {
        if self.vault_door() is Some(door) && habit.explores && self.torch > 150 {
          return self.close_in(door)
        }
        if self.at == floor.down {
          return self.take_stairs()
        }
        return self.close_in(floor.down)
      }
      if self.vault_door() is Some(door) {
        return self.close_in(door)
      }
      for at, cell in floor.cells {
        if cell == Light && floor.known[at] {
          return self.close_in(at)
        }
      }
      false
    }
    _ => self.acts > before || self.status != Playing
  }
}

///|
/// One step toward a cell, around everyone in between.
fn World::close_in(self : World, to : Int32) -> Bool {
  let floor = self.floor()
  let reach = floor.distances(self.at, at => {
    at == to || (floor.known[at] && floor.monster_at(at) is None)
  })
  if reach[to] <= 0 {
    return self.wait()
  }
  self.walk(first_step(reach, to))
}

///|
fn play(seed : Int32, habit : Habit, tally : Tally) -> Unit {
  let world = World::new(seed)
  let mut idle = 0
  let mut warned = false
  while world.status == Playing && idle < 4 && world.turn < 6000 {
    warned = world.danger() is (Grave | Lethal) || world.torch == 0
    if world.act_by(habit) {
      idle = 0
    } else {
      idle += 1
    }
    world.events.clear()
  }
  tally.turns += world.turn
  match world.status {
    Won => tally.wins += 1
    Playing => tally.stuck += 1
    Lost => if !warned { tally.sudden += 1 }
  }
}

///|
fn season(habit : Habit, games : Int32) -> Tally {
  let tally = { wins: 0, turns: 0, sudden: 0, stuck: 0, }
  for seed in 1..<=games {
    play(seed, habit, tally)
  }
  println(
    "\{games} games: \{tally.wins} won, \{tally.turns / games} turns, \{tally.sudden} sudden, \{tally.stuck} stuck",
  )
  tally
}

///|
let careful : Habit = { heeds: true, tests: true, uses: true, explores: true, }

///|
test "following the advice wins most games, and never ends without warning" {
  let tally = season(careful, 60)
  assert_true(tally.wins >= 36)
  assert_true(tally.wins <= 54)
  assert_eq(tally.sudden, 0)
  assert_eq(tally.stuck, 0)
}

///|
test "keeping unknown items for a crisis can still win" {
  let tally = season({ ..careful, tests: false, }, 40)
  assert_true(tally.wins >= 20)
  assert_eq(tally.stuck, 0)
}

///|
test "never using an item loses more" {
  let tally = season({ ..careful, tests: false, uses: false, }, 40)
  assert_true(tally.wins <= 14)
  assert_eq(tally.stuck, 0)
}

///|
test "trading blows with everyone loses" {
  let tally = season({ ..careful, heeds: false, }, 40)
  assert_true(tally.wins <= 4)
  assert_eq(tally.sudden, 0)
  assert_eq(tally.stuck, 0)
}

///|
test "running for the stairs mostly loses" {
  let tally = season({ ..careful, explores: false, }, 40)
  assert_true(tally.wins <= 10)
  assert_eq(tally.stuck, 0)
}

///|
test "waiting for things to happen ends in the cold or the dark" {
  for seed in 1..<=20 {
    let world = World::new(seed)
    while world.status == Playing && world.turn < 3000 {
      world.wait() |> ignore
      world.events.clear()
    }
    assert_eq(world.status, Lost)
  }
}
