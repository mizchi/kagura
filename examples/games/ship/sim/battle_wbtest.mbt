///|
/// A ship as it is on the way to the second battle, with these extra guns.
fn fitted(guns : Array[GunKind]) -> Ship {
  let ship = Ship::new()
  ship.room(Shield).level = 3
  ship.reactor += 1
  for kind in guns {
    ship.add_gun(kind) |> ignore
  }
  ship.share_power()
  ship
}

///|
/// A battle where the enemy holds its fire, so that only our shells matter.
fn quiet(ship : Ship, kind : FoeKind) -> Battle {
  let battle = Battle::new(ship, kind, rng=@random.Rng::new(7))
  battle.foe.guns.clear()
  battle
}

///|
fn Battle::pass(self : Battle, ticks : Int32) -> Unit {
  for _ in 0..<ticks {
    self.step()
  }
}

///|
fn Battle::load_all(self : Battle) -> Unit {
  for gun in self.ship.guns {
    gun.load = gun.kind.stats().load.to_double()
  }
}

///|
test "a volley does exactly what the forecast says" {
  for
    guns in (
      [[Twin], [Twin, Ripple], [Twin, Lance], [Light, Twin]] :
      Array[Array[GunKind]]) {
    for target in [Guns, Shield, Magazine] {
      let battle = quiet(fitted(guns), Hooker)
      battle.load_all()
      battle.aim(target) |> ignore
      let ready = battle.ready_guns()
      let promise = battle.forecast(ready)
      battle.fire(ready) |> ignore
      battle.pass(90)
      assert_eq(battle.foe.max_hull - battle.foe.hull, promise.damage)
      let blocked = battle.events.iter().filter(e => e is Blocked(true)).count()
      assert_eq(blocked, promise.blocked)
    }
  }
}

///|
test "the forecast for a full volley holds when we wait for it" {
  let battle = quiet(fitted([Twin]), Hooker)
  battle.aim(Magazine) |> ignore
  battle.load_all()
  battle.ship.guns[1].load = 100.0
  battle.foe.barrier.layers = 0
  let (guns, wait) = battle.full_volley()
  let promise = battle.forecast(guns, wait~)
  battle.pass(wait)
  battle.fire(guns) |> ignore
  battle.pass(90)
  assert_eq(battle.foe.max_hull - battle.foe.hull, promise.damage)
}

///|
test "guns fired together get past a shield that stops them one by one" {
  fn after(together : Bool) -> Int32 {
    let battle = quiet(fitted([Light, Light]), Ironclad)
    battle.aim(Magazine) |> ignore
    battle.load_all()
    if together {
      battle.fire([0, 1, 2]) |> ignore
      battle.pass(450)
    } else {
      for i in 0..<3 {
        battle.fire([i]) |> ignore
        battle.pass(150)
      }
    }
    battle.foe.max_hull - battle.foe.hull
  }

  assert_eq(after(false), 0)
  assert_eq(after(true), 4)
}

///|
test "against two layers, volleys win in half the time" {
  fn ticks(volley : Bool) -> Int32 {
    let mut sum = 0
    for seed in 1..<=10 {
      let ship = fitted([Twin])
      // Strong enough to see the end of the slower fight.
      ship.hull = 1000
      ship.reactor += 5
      let battle = Battle::new(ship, Hooker, rng=@random.Rng::new(seed))
      { ..sensible(), volley, pace: 20, flee: 0, }.fight(battle)
      sum += battle.clock
    }
    sum
  }

  let (together, apart) = (ticks(true), ticks(false))
  if together * 2 >= apart {
    fail("\{together} ticks together, \{apart} apart")
  }
}

///|
test "a wave opens the shield and a lance ignores it" {
  let battle = quiet(fitted([Ripple]), Hooker)
  battle.load_all()
  battle.aim(Magazine) |> ignore
  battle.fire([1]) |> ignore
  battle.pass(60)
  assert_eq(battle.foe.barrier.layers, 0)
  assert_eq(battle.foe.hull, battle.foe.max_hull)
  let battle = quiet(fitted([Lance]), Hooker)
  battle.load_all()
  battle.aim(Shield) |> ignore
  battle.fire([1]) |> ignore
  battle.pass(60)
  assert_eq(battle.foe.shield_limit(), 0)
}

///|
test "hits on the gun room slow the enemy down" {
  let battle = Battle::new(fitted([]), Ironclad, rng=@random.Rng::new(3))
  let gun = battle.foe.guns[0]
  let before = battle.foe.ticks_left(gun)
  battle.foe.room(Guns).unwrap().damage = 1
  assert_true(battle.foe.ticks_left(gun) > before)
}

///|
test "a broken room does less" {
  let battle = quiet(fitted([Twin]), Skiff)
  let ship = battle.ship
  assert_true(ship.gun_fed(1))
  ship.room(Guns).wreck(1)
  assert_true(ship.gun_fed(0))
  assert_false(ship.gun_fed(1))
  let dodge = ship.dodge()
  ship.room(Engine).wreck(1)
  assert_true(ship.dodge() < dodge)
  ship.room(Shield).wreck(1)
  let layers = ship.barrier.layers
  battle.step()
  assert_true(ship.barrier.layers < layers)
}

///|
test "the room shown before a shot is the room that is hit" {
  for seed in 1..<=8 {
    let battle = Battle::new(Ship::new(), Skiff, rng=@random.Rng::new(seed))
    let gun = battle.foe.guns[0]
    while !gun.aiming() {
      battle.step()
    }
    let shown = gun.target
    assert_true(battle.foe.ticks_left(gun) >= aim_warning - 1)
    battle.pass(battle.foe.ticks_left(gun) + flight + 1)
    for event in battle.events {
      match event {
        Struck(false, part, _) | Dodged(false, part) => assert_eq(part, shown)
        _ => ()
      }
    }
  }
}

///|
test "the threat shown for a gun counts the shells that come before its own" {
  for seed in 1..<=10 {
    let battle = Battle::new(fitted([]), Swift, rng=@random.Rng::new(seed))
    // Nothing is dodged, and one layer has to do for both guns.
    battle.ship.room(Engine).power = 0
    for gun in battle.foe.guns {
      gun.load = gun.stats.period.to_double() - 60.0
      gun.target = Sickbay
    }
    let threat = battle.foe.guns.fold(init=0, (sum, gun) => {
      sum + battle.threat(gun)
    })
    battle.pass(60 + flight + stagger * 3)
    let struck = battle.events.iter().filter(e => e is Struck(false, _, _))
    assert_eq(struck.count(), threat)
  }
}

///|
test "crew walk through the rooms between" {
  let battle = quiet(fitted([]), Skiff)
  let fitter = battle.ship.crew[1]
  assert_eq(fitter.room, Engine)
  fitter.send(Guns)
  battle.pass(walk_ticks * 2)
  assert_false(fitter.at(Guns))
  battle.pass(walk_ticks)
  assert_true(fitter.at(Guns))
  // Turning back in the middle of a step finishes the step first.
  fitter.send(Shield)
  battle.pass(5)
  fitter.send(Guns)
  battle.pass(walk_ticks - 5)
  assert_eq(fitter.room, Shield)
}

///|
test "hands make a room work better" {
  let ship = fitted([])
  let with_gunner = ship.load_speed()
  let engine = ship.dodge()
  for sailor in ship.crew {
    sailor.room = Sickbay
  }
  assert_true(with_gunner > ship.load_speed())
  assert_true(engine > ship.dodge())
}

///|
/// Ticks until our ship is calm again, and the pips broken on the way.
fn Battle::settle_down(self : Battle) -> (Int32, Int32) {
  let mut ticks = 0
  while ticks < 6000 && !self.ship.rooms.iter().all(room => room.calm()) {
    self.step()
    ticks += 1
  }
  let worn = self.events.iter().filter(e => e is Worn(_, _)).count()
  (ticks, worn)
}

///|
test "a fire grows and jumps when nobody comes" {
  let battle = quiet(fitted([]), Skiff)
  for sailor in battle.ship.crew {
    sailor.send(Engine)
    sailor.room = Engine
    sailor.route.clear()
  }
  battle.ship.room(Guns).fire = 35.0
  battle.pass(1400)
  assert_true(
    battle.ship.rooms.iter().filter(room => room.fire > 0.0).count() > 1,
  )
}

///|
test "hands put a fire out, and power in the workshop makes them faster" {
  fn run(power : Int32) -> Int32 {
    let battle = quiet(fitted([]), Skiff)
    battle.ship.room(Workshop).power = power
    battle.ship.room(Guns).fire = 60.0
    battle.ship.room(Guns).wreck(1)
    battle.settle_down().0
  }

  assert_true(run(0) < 6000)
  assert_true(run(2) < run(0))
}

///|
test "a leak stops the room until it is patched and drained" {
  let battle = quiet(fitted([]), Skiff)
  let ship = battle.ship
  let engine = ship.room(Engine)
  let fitter = ship.crew[1]
  fitter.room = Sickbay
  engine.hole = 100.0
  battle.pass(520)
  assert_eq(engine.working(), 0)
  fitter.send(Engine)
  battle.pass(900)
  assert_eq(engine.hole, 0.0)
  assert_true(engine.working() > 0)
}

///|
test "raiders wreck an empty ship, and hands together drive them out" {
  fn run(hands : Int32) -> (Bool, Double) {
    let battle = quiet(fitted([]), Skiff)
    for i, sailor in battle.ship.crew {
      sailor.room = if i < hands { Sickbay } else { Engine }
    }
    battle.board(Sickbay)
    battle.pass(700)
    let lost = battle.ship.crew.fold(init=0.0, (sum, s) => sum + 100.0 - s.hp)
    (battle.raiders.length() == 0, lost)
  }

  assert_false(run(0).0)
  assert_true(run(3).0)
  assert_true(run(3).1 < run(1).1)
}

///|
test "power moved to the engine dodges more and leaves sooner" {
  let battle = quiet(fitted([Twin]), Ironclad)
  let ship = battle.ship
  let engine = ship.room(Engine)
  while engine.power < engine.level && ship.remove_power(Guns) {
    ship.add_power(Engine) |> ignore
  }
  let ready = ship.dodge()
  let fast = ship.escape_speed()
  ship.remove_power(Engine) |> ignore
  assert_true(ready > ship.dodge())
  assert_true(fast > ship.escape_speed())
  assert_false(battle.flee())
  ship.escape = 100.0
  assert_true(battle.flee())
  assert_eq(battle.outcome, Escaped)
}

///|
/// Meet a bounty with a ship that is nearly lost, and go on to the end.
fn last_stand(seed : Int32, flee : Int32) -> Bool {
  let ship = fitted([Twin, Flamer])
  ship.hull = 7
  let battle = Battle::new(ship, Swift, bounty=true, rng=@random.Rng::new(seed))
  { ..sensible(), flee, }.fight(battle)
  battle.outcome != Sunk
}

///|
test "with little hull left, fleeing saves ships that fighting loses" {
  let mut fled = 0
  let mut stayed = 0
  for seed in 1..<=40 {
    if last_stand(seed, 30) {
      fled += 1
    }
    if last_stand(seed, 0) {
      stayed += 1
    }
  }
  assert_true(fled >= stayed + 8)
}

///|
test "the flagship does not let us go, and sends boats when it is hurt" {
  let battle = Battle::new(fitted([Twin]), Flagship, rng=@random.Rng::new(2))
  battle.ship.escape = 100.0
  assert_false(battle.flee())
  battle.foe.hull = battle.foe.max_hull / 2
  battle.step()
  assert_true(battle.events.iter().any(e => e is Desperate))
  assert_true(battle.foe.guns.iter().any(gun => gun.stats.shell == Boat))
}
