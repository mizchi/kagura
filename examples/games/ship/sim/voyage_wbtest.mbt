///|
/// Voyages per captain. Captains meet the same seas, so they can be compared.
let runs : Int32 = 40

///|
test "playing as the hints say usually wins, and each part of it matters" {
  let good = sensible().tally(runs)
  assert_true(good.wins * 100 >= runs * 70)
  assert_true(good.wins < runs)
  let without = [
    ("aim", { ..sensible(), aim: false, }),
    ("crew", { ..sensible(), crew: false, }),
    ("power", { ..sensible(), power: false, }),
  ]
  for entry in without {
    let hull = entry.1.tally(runs).hull
    if hull * 10 >= good.hull * 9 {
      fail("\{entry.0}: \{hull} hull without, \{good.hull} with")
    }
  }
}

///|
test "waiting for a volley beats firing each gun as it loads" {
  let quick = { ..sensible(), pace: 20, }
  let together = quick.tally(runs).hull
  let apart = { ..quick, volley: false, }.tally(runs).hull
  assert_true(apart * 10 < together * 9)
}

///|
test "a captain who only fires sinks" {
  let captain : Captain = {
    volley: false,
    aim: false,
    crew: false,
    power: false,
    flee: 0,
    bounty: 99,
    pace: 60,
  }
  assert_true(captain.tally(runs).wins * 10 <= runs)
}

///|
test "a poor captain who flees gets farther than one who does not" {
  let poor = { ..sensible(), aim: false, power: false, bounty: 99, }
  let fleeing = poor.tally(runs).last
  let staying = { ..poor, flee: 0, }.tally(runs).last
  assert_true(fleeing * 2 >= staying * 3)
}

///|
test "a battle left alone is lost" {
  let voyage = Voyage::new(1)
  voyage.sail(0) |> ignore
  let battle = voyage.battle.unwrap()
  for _ in 0..<60000 {
    battle.step()
  }
  assert_eq(battle.outcome, Sunk)
}

///|
/// Take every decision at random. Wherever that leads, there is a next step.
fn wander(seed : Int32) -> Voyage raise {
  let voyage = Voyage::new(seed)
  let dice = @random.Rng::new(seed * 77 + 5)
  let captain = sensible()
  for _ in 0..<200 {
    match voyage.stage {
      Chart => {
        let ways = voyage.ways()
        assert_true(ways.length() > 0)
        assert_true(voyage.sail(dice.pick(ways)))
      }
      Fight => {
        captain.fight(voyage.battle.unwrap(), limit=60000)
        voyage.settle()
        assert_true(voyage.stage != Fight)
      }
      Choose => {
        let page = voyage.page.unwrap()
        let open = page.deals
          .mapi((i, deal) => (i, deal))
          .filter(entry => voyage.deal_problem(entry.1) == "")
        assert_true(open.length() > 0)
        assert_true(voyage.choose(dice.pick(open).0))
      }
      News => assert_true(voyage.depart())
      Trade => {
        // Sell as many guns as they will take, then waste the money.
        for _ in 0..<max_guns {
          voyage.sell(dice.below(voyage.ship.guns.length())) |> ignore
        }
        assert_true(
          voyage.ship.guns
          .iter()
          .any(gun => gun.kind.stats().shell.damage() > 0),
        )
        for _ in 0..<6 {
          voyage.buy(dice.pick(voyage.wares)) |> ignore
        }
        assert_true(voyage.depart())
      }
      Arrived | Sunk => return voyage
    }
    assert_true(voyage.coins >= 0)
    assert_true(voyage.ship.spare() >= 0)
  }
  voyage
}

///|
test "no choice leaves the voyage stuck" {
  for seed in 1..<=40 {
    assert_true(wander(seed).stage is (Arrived | Sunk))
  }
}

///|
test "the chart leads from every place to the harbor" {
  for seed in 1..<=30 {
    let voyage = Voyage::new(seed)
    assert_eq(voyage.map.length(), columns)
    for column in 1..<columns {
      let here = voyage.map[column]
      let reached = here.map(_ => false)
      for place in voyage.map[column - 1] {
        assert_true(place.next.length() > 0)
        for row in place.next {
          reached[row] = true
        }
      }
      assert_true(reached.iter().all(seen => seen))
    }
    // A new part of the game is always met in a battle.
    for column in [shield_column, crew_column, power_column, raid_column] {
      assert_true(
        voyage.map[column]
        .iter()
        .all(place => place.kind is (Sea(_) | Bounty(_))),
      )
    }
  }
}

///|
test "the same seed gives the same voyage" {
  let first = sensible().travel(3)
  let second = sensible().travel(3)
  assert_eq(first.snapshot(), second.snapshot())
}

///|
test "a deal does what it shows" {
  let voyage = Voyage::new(1)
  voyage.stage = Choose
  voyage.coins = 20
  voyage.ship.hull = 10
  voyage.page = Some({
    kind: Visit(Toll),
    deals: [
      deal("dear", [Coins(1)], price=21),
      deal("fair", [Hull(6), Reactor], price=14),
    ],
  })
  inspect(
    voyage.deal_problem(voyage.page.unwrap().deals[0]),
    content="金貨が 1 枚足りません。",
  )
  assert_false(voyage.choose(0))
  let power = voyage.ship.reactor
  assert_true(voyage.choose(1))
  assert_eq((voyage.coins, voyage.ship.hull), (6, 16))
  assert_eq(voyage.ship.reactor, power + 1)
}

///|
test "chances add up, and an accident never sinks the ship" {
  let voyage = Voyage::new(4)
  for place in [Rescue, Wreck, Inlet, Toll] {
    for deal in voyage.visit(place).deals {
      assert_eq(deal.chances.fold(init=0, (sum, c) => sum + c.percent), 100)
    }
  }
  voyage.ship.hull = 2
  voyage.gain(Hull(-5))
  assert_eq(voyage.ship.hull, 1)
}

///|
test "a gun brings its own power and takes it back" {
  let voyage = Voyage::new(1)
  let ship = voyage.ship
  let before = ship.reactor
  voyage.gain(Weapon(Twin))
  assert_eq(ship.reactor, before + 2)
  assert_true(ship.gun_fed(0) && ship.gun_fed(1))
  assert_true(voyage.sell(1))
  assert_eq(ship.reactor, before)
  // The last gun that can sink a ship is not for sale.
  assert_true(voyage.sell_problem(0) != "")
  voyage.gain(Weapon(Ripple))
  assert_true(voyage.sell_problem(0) != "")
  assert_true(voyage.sell(1))
}
