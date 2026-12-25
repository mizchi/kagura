///|
/// A run at the door of its first battle, with a purse.
fn at_first_battle(gold~ : Int32 = 100) -> Run {
  let run = Run::new(1)
  run.embark(0)
  run.visit(run.paths()[0]) |> ignore
  run.relics.clear()
  run.gold = gold
  run
}

///|
test "a run begins with a backer and then the map" {
  let run = Run::new(4)
  guard run.stage is Embark(patrons) else { fail("no backers") }
  assert_eq(patrons.length(), 3)
  run.embark(1)
  assert_true(run.stage is Road)
  assert_eq(run.relics, [patrons[1].relic])
  assert_eq(run.party.map(hero => hero.kind), patrons[1].heroes)
  assert_false(run.visit(run.nodes.length() - 1))
  assert_true(run.visit(run.paths()[0]))
  assert_true(run.stage is Prepare(_))
}

///|
test "three alike become one with another star and keep what they held" {
  let run = at_first_battle()
  run.party.clear()
  run.enlist(0, 1)
  run.enlist(0, 1)
  run.bag.push(0)
  run.bag.push(1)
  let first = run.party[0].id
  assert_true(run.equip(first, 0))
  assert_true(run.equip(run.party[1].id, 0))
  run.shop[0] = 0
  assert_true(run.buy(0))
  assert_eq(run.party.length(), 1)
  assert_eq((run.party[0].id, run.party[0].stars), (first, 2))
  assert_eq(run.party[0].items, [0, 1])
  assert_true(run.news.iter().any(news => news is Raised(_)))
}

///|
test "two runes join on a hero, and there is room for only so many items" {
  let run = at_first_battle()
  let id = run.party[0].id
  for item in [0, 1, 10, 11, 12] {
    run.bag.push(item)
  }
  assert_true(run.equip(id, 0))
  assert_eq(run.fitting(id, 1), combine(0, 1).map(made => (0, made)))
  assert_true(run.equip(id, 0))
  assert_true(run.equip(id, 0))
  assert_true(run.equip(id, 0))
  assert_eq(run.party[0].items.length(), attunement)
  assert_false(run.equip(id, 0))
  assert_true(run.unequip(id, 0))
  assert_eq(run.party[0].items.length(), attunement - 1)
}

///|
test "heroes trade places, and no more stand on the board than allowed" {
  let run = at_first_battle()
  run.party.clear()
  for kind in 0..<5 {
    run.enlist(kind, 1)
  }
  assert_eq(run.fielded().length(), run.limit())
  let waiting = run.party.iter().find_first(hero => hero.cell < 0).unwrap()
  let empty = cell_at(1, 4)
  assert_false(run.station(waiting.id, empty))
  let out = run.fielded()[0]
  let cell = out.cell
  assert_true(run.station(waiting.id, cell))
  assert_eq((waiting.cell, out.cell), (cell, -1))
  assert_true(out.seat >= 0)
  assert_false(run.station(waiting.id, cell_at(half, 0)))
}

///|
test "gold is spent and never owed" {
  let run = at_first_battle(gold=0)
  for slot in 0..<run.shop.length() {
    assert_false(run.buy(slot))
  }
  assert_false(run.reroll() || run.learn())
  run.gold = reroll_price + lesson_price
  assert_true(run.reroll() && run.learn())
  assert_eq(run.gold, 0)
  let before = run.party.length()
  assert_true(run.sell(run.party[0].id))
  assert_eq(run.party.length(), before - 1)
  assert_true(run.gold > 0)
}

///|
test "faces kept for the next battle are still there" {
  let run = at_first_battle()
  let shop = run.shop.copy()
  run.hold()
  guard run.stage is Prepare(foes) else { fail("no battle") }
  run.prepare(foes)
  assert_eq(run.shop, shop)
  assert_false(run.held)
}

///|
test "a defeat costs fate, and without fate the run ends" {
  let run = at_first_battle()
  run.party.clear()
  run.party.push({ id: 90, kind: 5, stars: 1, cell: 0, seat: -1, items: [], })
  guard run.stage is Prepare(foes) else { fail("no battle") }
  let hard = { ..foes, health: 900, damage: 900, }
  run.stage = Prepare(hard)
  let before = run.fate
  guard run.begin() is Some(battle) else { fail("cannot begin") }
  assert_eq(battle.finish(), Lost)
  run.conclude(battle)
  guard run.report is Some(report) else { fail("no report") }
  assert_eq(run.fate, before - report.lost_fate)
  assert_true(report.lost_fate > 0 && run.stage is Road)
  run.stage = Prepare(hard)
  run.fate = 1
  guard run.begin() is Some(again) else { fail("cannot begin") }
  again.finish() |> ignore
  run.conclude(again)
  assert_true(run.stage is Ended(false))
  assert_eq(run.fate, 0)
}

///|
test "inspiration in a battle is spent once and helps every living hero" {
  let run = at_first_battle()
  guard run.begin() is Some(battle) else { fail("cannot begin") }
  assert_eq(run.inspiration, 1)
  assert_true(run.inspire(battle))
  assert_true(battle.living(Ours).iter().all(fighter => fighter.blessed))
  assert_false(run.inspire(battle))
  assert_eq(run.inspiration, 0)
}

///|
test "what the merchant and the stories take can be paid" {
  let run = at_first_battle(gold=5)
  run.stage = Trade([
    { prize: Item(0), price: 5, },
    { prize: Fate(4), price: 5, },
  ])
  assert_true(run.trade(0))
  assert_false(run.trade(0))
  assert_eq((run.gold, run.bag), (0, [0]))
  for index, happening in happenings {
    for i, choice in happening.choices {
      run.stage = Happen(index)
      run.gold = 0
      let could = run.affords(choice)
      assert_eq(run.choose(i), could)
      assert_true(run.gold >= 0 && run.fate > 0)
    }
    // Something can always be done.
    assert_true(happening.choices.iter().any(choice => run.affords(choice)))
  }
}

///|
/// Play on without thinking much, for `steps` stops at most.
fn wander(run : Run, steps : Int32) -> Unit {
  for _ in 0..<steps {
    match run.stage {
      Embark(_) => run.embark(0)
      Road => run.visit(run.paths()[0]) |> ignore
      Prepare(_) => {
        for slot in 0..<run.shop.length() {
          run.buy(slot) |> ignore
        }
        if run.begin() is Some(battle) {
          battle.finish() |> ignore
          run.conclude(battle)
        } else {
          return
        }
      }
      Spoils(_) => if !run.take(0) { run.skip() }
      Camp => run.spend_evening(0) |> ignore
      Happen(_) => run.choose(0) |> ignore
      Told(_) | Trade(_) => run.leave()
      Ended(_) => return
    }
  }
}

///|
test "a saved run goes on exactly as the one that was not" {
  for seed in 1..<5 {
    for steps in [1, 4, 9, 16] {
      let run = Run::new(seed)
      wander(run, steps)
      guard Run::restore(run.save()) is Some(copy) else {
        fail("cannot restore")
      }
      assert_eq(copy.save(), run.save())
      wander(run, 12)
      wander(copy, 12)
      assert_eq(copy.save(), run.save())
    }
  }
}

///|
test "text that is no saved run is refused" {
  for text in ["", "{}", "null", "[1,2]", "{\"seed\":1}"] {
    assert_true(Run::restore(text) is None)
  }
  let run = Run::new(2)
  run.embark(0)
  let broken = run.save().replace(old="\"floor\":0", new="\"floor\":9")
  assert_true(Run::restore(broken) is None)
}
