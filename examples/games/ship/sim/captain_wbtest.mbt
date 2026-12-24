///|
/// How an automatic captain plays. Each flag is one thing the game asks the
/// player to do, so turning it off measures what it is worth.
priv struct Captain {
  /// Hold fire until every powered gun is loaded.
  volley : Bool
  /// Stop the guns first, then blow up the magazine; else always the magazine.
  aim : Bool
  /// Send hands to fires, leaks, raiders and broken rooms.
  crew : Bool
  /// Shift power when a room breaks or a blow is coming.
  power : Bool
  /// Leave when the hull is this low.
  flee : Int32
  /// Take the tougher ships while the hull is above this.
  bounty : Int32
  /// Ticks between looks at the ship: a slow captain reacts late.
  pace : Int32
}

///|
/// Plays as the hints say, and looks at the ship every two seconds.
fn sensible() -> Captain {
  {
    volley: true,
    aim: true,
    crew: true,
    power: true,
    flee: 7,
    bounty: 17,
    pace: 120,
  }
}

///|
fn Captain::choose_target(self : Captain, battle : Battle) -> Part {
  let foe = battle.foe
  if !self.aim {
    return Magazine
  }
  let guns_hurt = match foe.room(Guns) {
    Some(room) => room.damage
    None => 0
  }
  fn working(part : Part) -> Int32 {
    match foe.room(part) {
      Some(room) => room.working()
      None => 0
    }
  }

  if foe.hull <= 4 {
    Magazine
  } else if working(Engine) > 0 && foe.dodge() >= 30 {
    Engine
  } else if guns_hurt == 0 {
    Guns
  } else if working(Shield) > 1 {
    Shield
  } else {
    Magazine
  }
}

///|
/// Rooms by how badly they need hands.
fn urgency(battle : Battle, part : Part) -> Double {
  let room = battle.ship.room(part)
  let raiders = battle.raiders.iter().filter(r => r.room == part).count()
  if raiders > 0 {
    return 100.0
  }
  if room.fire > 0.0 {
    return 80.0 + room.fire / 10.0
  }
  let weight = match part {
    Guns => 9.0
    Shield => 8.0
    Engine => 6.0
    _ => 3.0
  }
  if room.hole > 0.0 {
    return 50.0 + weight
  }
  if room.damage > 0 {
    return 20.0 + weight
  }
  0.0
}

///|
fn Captain::order_crew(_self : Captain, battle : Battle) -> Unit {
  let ship = battle.ship
  let free = ship.crew.filter(sailor => sailor.up())
  let wants : Array[(Part, Int32)] = []
  let parts = our_parts.filter(part => urgency(battle, part) > 0.0)
  parts.sort_by((a, b) => {
    if urgency(battle, a) > urgency(battle, b) {
      -1
    } else {
      1
    }
  })
  for part in parts {
    let boarded = battle.raiders.iter().any(raider => raider.room == part)
    wants.push((part, if boarded { 3 } else { 1 }))
  }
  for part in [Guns, Shield, Engine] {
    wants.push((part, 1))
  }
  for want in wants {
    for _ in 0..<want.1 {
      let mut best : Sailor? = None
      let mut near = 99.0
      for sailor in free {
        let far = route(sailor.room, want.0).length().to_double() -
          (if sailor.role == Gunner && want.0 == Guns { 0.5 } else { 0.0 })
        if far < near {
          near = far
          best = Some(sailor)
        }
      }
      guard best is Some(sailor) else { return }
      free.retain(other => !physical_equal(other, sailor))
      if sailor.bound_for() != want.0 {
        sailor.send(want.0)
      }
    }
  }
}

///|
fn Captain::share(self : Captain, battle : Battle) -> Unit {
  let ship = battle.ship
  let leaving = ship.hull <= self.flee && battle.foe.kind != Flagship
  let trouble = our_parts.iter().any(part => urgency(battle, part) > 0.0)
  let heavy = battle.foe.guns
    .iter()
    .any(gun => gun.aiming() && gun.stats.shell.ignores_shield())
  let guns = Array::make(ship.gun_need(), Guns)
  let order : Array[Part] = if leaving {
    [Engine, Engine, Engine, Engine, Shield, Shield, Shield, ..guns]
  } else if heavy {
    [..guns, Engine, Engine, Engine, Engine, Shield, Shield, Shield, Workshop]
  } else if trouble {
    [
      ..guns,
      Shield,
      Shield,
      Workshop,
      Workshop,
      Shield,
      Engine,
      Engine,
      Engine,
      Shield,
      Engine,
      Workshop,
    ]
  } else {
    [..guns, Shield, Shield, Engine, Shield, Engine, Engine, Shield, Engine]
  }
  for part in powered {
    ship.room(part).power = 0
  }
  // Broken rooms come last: their first pips would be wasted.
  for sound in [true, false] {
    for part in order {
      let room = ship.room(part)
      if !sound || part == Guns || room.damage == 0 {
        ship.add_power(part) |> ignore
      }
    }
  }
}

///|
fn Captain::fight(
  self : Captain,
  battle : Battle,
  limit~ : Int32 = 30000,
) -> Unit {
  while battle.outcome == Fighting && battle.clock < limit {
    if battle.clock % self.pace == 0 {
      battle.aim(self.choose_target(battle)) |> ignore
      if self.crew {
        self.order_crew(battle)
      }
      if self.power {
        self.share(battle)
      }
      let ready = battle.ready_guns()
      if ready.length() > 0 {
        let (_, wait) = battle.full_volley()
        // With the shield up, one shell alone is wasted. With it down, waiting is.
        if !self.volley || wait == 0 || battle.forecast(ready).blocked == 0 {
          battle.fire(ready) |> ignore
        }
      }
      if battle.ship.hull <= self.flee && battle.foe.hull > battle.ship.hull {
        battle.flee() |> ignore
      }
    }
    battle.step()
    battle.events.clear()
  }
}

///|
/// Worth of a place, given the state of the ship.
fn Captain::value(self : Captain, voyage : Voyage, row : Int32) -> Int32 {
  let hurt = voyage.ship.max_hull - voyage.ship.hull
  match voyage.map[voyage.column + 1][row].kind {
    Inlet => 6 + hurt
    Market => 5 + voyage.coins / 6 + hurt / 2
    Rescue => 8
    Wreck => 8
    Toll => 2
    Bounty(_) => if voyage.ship.hull > self.bounty { 10 } else { 0 }
    Sea(_) => if hurt < 6 { 7 } else { 3 }
  }
}

///|
fn shop(voyage : Voyage) -> Unit {
  while voyage.ship.hull <= voyage.ship.max_hull - planks - 5 &&
        voyage.buy(Planks) {

  }
  for ware in voyage.wares.copy() {
    if ware is Cannon(_) && voyage.ship.guns.length() < 3 {
      voyage.buy(ware) |> ignore
    }
  }
  for ware in [Boiler, Extend(Shield), Boiler, Extend(Engine), Planks] {
    voyage.buy(ware) |> ignore
  }
}

///|
fn pick_deal(voyage : Voyage) -> Int32 {
  guard voyage.page is Some(page) else { return 0 }
  let hurt = voyage.ship.max_hull - voyage.ship.hull
  let mut best = 0
  let mut top = -1000
  for i, deal in page.deals {
    if voyage.deal_problem(deal) != "" {
      continue
    }
    let mut value = -deal.price * 10
    for chance in deal.chances {
      for gain in chance.gains {
        value += chance.percent *
          (match gain {
            Coins(n) => n * 10
            Hull(n) => if n > 0 { n.min(hurt) * 18 } else { n * 22 }
            Weapon(_) => 280
            Hand => 250
            Reactor => 200
            Level(_) => 110
            Fight(_) => -60
          }) /
          100
      }
    }
    if value > top {
      top = value
      best = i
    }
  }
  best
}

///|
/// Take a voyage to its end. A captain who cannot win a battle stays in it
/// until it is lost, so this always ends.
fn Captain::travel(self : Captain, seed : Int32) -> Voyage {
  let voyage = Voyage::new(seed)
  while true {
    match voyage.stage {
      Chart => {
        let ways = voyage.ways()
        let mut best = ways[0]
        for row in ways {
          if self.value(voyage, row) > self.value(voyage, best) {
            best = row
          }
        }
        voyage.sail(best) |> ignore
      }
      Fight => {
        guard voyage.battle is Some(battle) else { break }
        self.fight(battle)
        voyage.settle()
        if voyage.stage == Fight {
          break
        }
      }
      Choose => voyage.choose(pick_deal(voyage)) |> ignore
      News => voyage.depart() |> ignore
      Trade => {
        shop(voyage)
        voyage.depart() |> ignore
      }
      Arrived | Sunk => break
    }
  }
  voyage
}

///|
priv struct Tally {
  mut wins : Int32
  /// Voyages that got as far as the flagship.
  mut last : Int32
  /// Hull left at the harbor, all voyages together: the same as wins, but with
  /// less noise.
  mut hull : Int32
}

///|
fn Captain::tally(self : Captain, runs : Int32) -> Tally {
  let tally : Tally = { wins: 0, last: 0, hull: 0, }
  for seed in 1..<=runs {
    let voyage = self.travel(seed)
    if voyage.stage == Arrived {
      tally.wins += 1
      tally.hull += voyage.ship.hull
    }
    if voyage.column == columns - 1 {
      tally.last += 1
    }
  }
  tally
}
