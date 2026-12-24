///|
fn post(kind : Kind, column : Int32, row : Int32) -> Post {
  { kind, stars: 1, column, row, }
}

///|
/// Put a unit in the campaign without the shop's luck.
fn Campaign::enlist(self : Campaign, kind : Kind, place : Place) -> Recruit {
  let unit : Recruit = { id: self.next_id, kind, stars: 1, place, paid: 1, }
  self.next_id += 1
  self.units.push(unit)
  unit
}

///|
test "the first battle is won by buying three and placing them" {
  for seed in 1..<=30 {
    let campaign = Campaign::new(seed)
    // The first three cards, whatever they are, on the first free cells.
    for i in 0..<3 {
      let unit = campaign.buy(i).unwrap()
      if unit.place is Bench(_) {
        assert_true(campaign.move_unit(unit, Board(3, i)))
      }
    }
    campaign.fight()
    while campaign.phase == Fight {
      campaign.step()
    }
    assert_eq((seed, campaign.harm), (seed, 0))
  }
}

///|
test "three copies become one unit that keeps its place and its price" {
  let campaign = Campaign::new(1)
  let placed = campaign.enlist(Archer, Board(1, 1))
  campaign.enlist(Archer, Bench(0)) |> ignore
  campaign.shop[0] = Some(Archer)
  let merged = campaign.buy(0).unwrap()
  assert_eq(merged.id, placed.id)
  assert_eq((merged.stars, merged.place, merged.paid), (2, Board(1, 1), 3))
  assert_eq(campaign.units.length(), 1)
  assert_eq(merged.refund(), 2)
}

///|
test "a full bench still takes a third copy" {
  let campaign = Campaign::new(1)
  for i in 0..<bench_size {
    campaign.enlist(if i < 2 { Blade } else { recruits[i + 2] }, Bench(i))
    |> ignore
  }
  campaign.gold = 9
  campaign.shop[0] = Some(Archer)
  campaign.shop[1] = Some(Blade)
  assert_true(campaign.buy(0) is None)
  assert_true(campaign.buy_problem(0) != "")
  assert_eq(campaign.buy(1).unwrap().stars, 2)
}

///|
test "bonds count different kinds only" {
  assert_eq(count_bonds([Blade, Blade, Blade]), [0, 1, 0, 1, 0, 0])
  assert_eq(bond_levels([Shield, Flame, Hammer]), [2, 0, 0, 1, 0, 0])
  // Every home and craft can reach its second step.
  for bond in bonds {
    let kinds = recruits.filter(kind => {
      kind.stats().home == bond || kind.stats().craft == bond
    })
    assert_true(kinds.length() >= 3)
  }
}

///|
test "interest steps every five gold and stops at the cap" {
  let campaign = Campaign::new(1)
  assert_eq(campaign.income(true, 20).interest, 0)
  campaign.round = 5
  let steps = [4, 5, 9, 10, 15, 40].map(gold => {
    campaign.income(true, gold).interest
  })
  assert_eq(steps, [0, 1, 1, 2, 3, 3])
}

///|
test "the shown income is the one that is paid" {
  let campaign = Campaign::new(3)
  campaign.round = 7
  campaign.gold = 11
  campaign.enlist(Hammer, Board(3, 1)).stars = 3
  campaign.enlist(Hammer, Board(3, 2)).stars = 3
  campaign.enlist(Crossbow, Board(0, 0)).stars = 3
  let shown = campaign.income(true, campaign.gold).total()
  campaign.watch(sensible)
  assert_eq(campaign.harm, 0)
  campaign.proceed()
  assert_eq(campaign.gold, 11 + shown)
}

///|
test "an advance moves gold earlier and costs only that round's interest" {
  let campaign = Campaign::new(1)
  assert_false(campaign.advance())
  campaign.round = 7
  campaign.gold = 0
  let plain = campaign.income(true, 0).total()
  assert_true(campaign.advance())
  assert_eq(campaign.gold + campaign.income(true, 0).total(), plain)
  assert_eq(campaign.income(true, 15).interest, 0)
  assert_false(campaign.advance())
  campaign.advanced = false
  campaign.round = last_round
  assert_false(campaign.advance())
}

///|
test "losing again pays more, winning resets it" {
  let campaign = Campaign::new(1)
  assert_eq(campaign.income(false, 0).outcome, 2)
  campaign.losing = 1
  assert_eq(campaign.income(false, 0).outcome, 3)
  assert_eq(campaign.income(true, 0).outcome, 1)
}

///|
test "moving onto a unit trades places, and the board has a limit" {
  let campaign = Campaign::new(1)
  let shield = campaign.enlist(Shield, Board(3, 0))
  let archer = campaign.enlist(Archer, Board(0, 0))
  campaign.enlist(Blade, Board(3, 1)) |> ignore
  let spear = campaign.enlist(Spear, Bench(4))
  assert_true(campaign.move_unit(shield, Board(0, 0)))
  assert_eq(archer.place, Board(3, 0))
  assert_true(campaign.move_problem(spear, Board(2, 2)) != "")
  assert_true(campaign.move_unit(spear, Board(3, 0)))
  assert_eq(archer.place, Bench(4))
  assert_false(campaign.move_unit(spear, Board(4, 0)))
}

///|
test "a rematch takes the loss back and leaves shop and gold alone" {
  let campaign = Campaign::new(1)
  campaign.enlist(Archer, Board(3, 0)) |> ignore
  let gold = campaign.gold
  let shop = campaign.shop.copy()
  campaign.watch(sensible)
  assert_true(campaign.harm > 0)
  assert_true(campaign.rematch())
  assert_eq((campaign.health, campaign.losses[0]), (start_health, 0))
  assert_eq((campaign.gold, campaign.rematches), (gold, 1))
  assert_eq(campaign.shop, shop)
  assert_true(campaign.phase == Prepare)
}

///|
test "a bolt breaks a charge and ignores armor" {
  let battle = Battle::new([post(Blade, 3, 0)], [post(Flame, 7, 3)], round=2)
  let flame = battle.fighters[1]
  while flame.charging == 0 {
    battle.step()
  }
  assert_false(battle.command(Bolt, grid.cell(1, 1)))
  assert_true(battle.command(Bolt, grid.cell(6, 2)))
  assert_eq((flame.charging, flame.stunned), (0, bolt_stun))
  assert_eq(flame.taken, battle.bolt_damage)
  assert_false(battle.command(Bolt, grid.cell(6, 2)))
}

///|
test "a ward heals and halves what comes next" {
  let battle = Battle::new([post(Blade, 3, 0)], [post(Blade, 4, 0)], round=8)
  let ours = battle.fighters[0]
  ours.hp = 100
  assert_true(battle.command(Ward, grid.cell(3, 0)))
  assert_true(ours.hp > 100)
  assert_eq(battle.wound(ours, 40, false, Blade), 20)
}

///|
/// How many of a team the first blow of one enemy catches. Archers within
/// their range stay where they were put.
fn first_catch(kind : Kind, cells : Array[(Int32, Int32)]) -> Int32 {
  let battle = Battle::new(
    cells.map(at => post(Archer, at.0, at.1)),
    [post(kind, 5, 1)],
    round=4,
  )
  while battle.widest.get(kind) is None {
    battle.step()
  }
  battle.widest[kind]
}

///|
test "fire spreads to neighbors but not across a diagonal" {
  assert_eq(first_catch(Flame, [(1, 1), (1, 2), (0, 1)]), 3)
  assert_eq(first_catch(Flame, [(1, 1), (0, 2), (0, 0)]), 1)
}

///|
test "a cannon rakes the fullest row" {
  assert_eq(first_catch(Cannon, [(2, 2), (1, 2), (0, 2), (1, 0)]), 3)
  assert_eq(first_catch(Cannon, [(2, 0), (1, 1), (0, 2), (1, 3)]), 1)
}

///|
test "a jumper goes for the farthest, so a shield can take the blow" {
  let ours = [post(Blade, 3, 1), post(Archer, 0, 1)]
  let open = Battle::new(ours, [post(Shadow, 4, 1)], round=5)
  assert_true(open.first_target(open.fighters[2]).unwrap().kind == Archer)
  let guarded = Battle::new(
    [post(Shield, 0, 0), post(Archer, 1, 1)],
    [post(Shadow, 4, 1)],
    round=5,
  )
  let shadow = guarded.fighters[2]
  assert_true(guarded.first_target(shadow).unwrap().kind == Shield)
  while shadow.swung_at < 0 {
    guarded.step()
  }
  assert_true(guarded.fighters[shadow.target].kind == Shield)
}

///|
test "a run repeats from its seed" {
  let a = autoplay(7, sensible)
  let b = autoplay(7, sensible)
  assert_eq(a.snapshot(), b.snapshot())
  assert_eq(a.losses, b.losses)
}

///|
test "every enemy stands on its own cell of its own side" {
  for choices in lineups {
    for team in choices {
      for i, one in team.posts {
        assert_true(one.column >= half && one.column < grid.columns)
        for other in team.posts[i + 1:] {
          assert_true(one.column != other.column || one.row != other.row)
        }
      }
    }
  }
}

///|
test "a round can be given up only when nobody could be fielded" {
  let campaign = Campaign::new(1)
  assert_false(campaign.can_fight())
  campaign.gold = 0
  assert_true(campaign.can_fight())
  let unit = campaign.enlist(Blade, Bench(0))
  assert_false(campaign.can_fight())
  assert_true(campaign.move_unit(unit, Board(3, 0)))
  assert_true(campaign.can_fight())
}
