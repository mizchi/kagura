///|
/// Where the pointer is over a spot. Only places need a real position.
fn spot_at(id : String) -> (Double, Double) {
  read_place(id).map_or((0.0, 0.0), place_center)
}

///|
/// Press on one spot and let go over another, as a mouse or a finger does.
fn Autochess::drag(self : Autochess, from : String, to : String) -> Unit {
  let (x, y) = spot_at(from)
  @kit.Game::step(self, { ..@kit.Frame::clicking(from), x, y, })
  let (x, y) = spot_at(to)
  @kit.Game::step(self, {
    ..@kit.Frame::idle(),
    released: true,
    drop: to,
    hover: to,
    x,
    y,
  })
}

///|
fn Autochess::click(self : Autochess, id : String) -> Unit {
  self.drag(id, id)
}

///|
/// Let a battle run to its report.
fn Autochess::watch(self : Autochess) -> Unit {
  while self.campaign.phase == Fight {
    @testing.wait(self, 1)
  }
  @testing.wait(self, report_delay + 2)
}

///|
fn started() -> Autochess {
  let game = Autochess::new()
  game.click("start")
  game
}

///|
test "from the title to the first win with clicks alone" {
  let game = Autochess::new()
  @testing.look(game) |> ignore
  game.click("start")
  @testing.look(game) |> ignore
  for i, at in ["cell_3_1", "cell_3_2", "cell_1_0"] {
    // A bought unit is in hand while the board has room.
    game.click("shop_\{i}")
    @testing.look(game) |> ignore
    if game.held >= 0 {
      game.click(at)
    }
  }
  assert_true(game.campaign.fielded().length() >= 2)
  game.click("fight")
  @testing.wait(game, 120)
  @testing.look(game) |> ignore
  game.watch()
  assert_eq(game.campaign.harm, 0)
  @testing.look(game) |> ignore
  game.click("proceed")
  assert_eq(game.campaign.round, 2)
  assert_true(game.news is Some(Orders))
  @testing.look(game) |> ignore
  game.click("news")
  assert_true(game.news is None)
  @testing.look(game) |> ignore
}

///|
test "a card can be dragged straight onto the board, and a unit off it" {
  let game = started()
  game.drag("shop_0", "cell_3_1")
  assert_true(game.campaign.at(Board(3, 1)) is Some(_))
  game.drag("cell_3_1", "cell_0_3")
  assert_true(game.campaign.at(Board(3, 1)) is None)
  assert_true(game.campaign.at(Board(0, 3)) is Some(_))
  game.drag("cell_0_3", "bench_5")
  assert_true(game.campaign.at(Bench(5)) is Some(_))
  assert_eq(game.held, -1)
}

///|
test "a second click on the same unit puts it down where it was" {
  let game = started()
  game.drag("shop_0", "cell_3_1")
  game.click("cell_3_1")
  assert_true(game.held >= 0)
  game.click("cell_3_1")
  assert_eq(game.held, -1)
}

///|
test "refusals say why" {
  let game = started()
  for i in 0..<4 {
    game.click("shop_\{i}")
  }
  game.click("shop_4")
  inspect(game.notice.text(), content="金が足りません。")
  let unit = game.campaign.units[0]
  game.held = unit.id
  game.click("cell_5_0")
  inspect(game.notice.text(), content="右側は敵の陣地です。")
  @testing.look(game) |> ignore
}

///|
test "the held unit can be sold" {
  let game = started()
  game.click("shop_0")
  let gold = game.campaign.gold
  game.click("sell")
  assert_eq((game.campaign.units.length(), game.campaign.gold), (0, gold + 1))
}

///|
test "the bond preview matches what placing does" {
  let game = started()
  for i in 0..<3 {
    game.click("shop_\{i}")
  }
  let bench = game.campaign.units.filter(unit => unit.place is Bench(_))
  for column, unit in bench {
    game.held = unit.id
    game.hover = cell_id(column, 0)
    let shown = game.bonds_after().unwrap()
    game.click(cell_id(column, 0))
    let kinds = game.campaign.fielded().map(unit => unit.kind)
    assert_eq(shown, @sim.count_bonds(kinds))
  }
}

///|
test "the order is aimed and given with two clicks, slowing the battle" {
  let game = started()
  for i in 0..<3 {
    game.drag("shop_\{i}", "cell_3_\{i}")
  }
  game.click("fight")
  game.watch()
  game.click("proceed")
  game.click("news")
  game.click("fight")
  @testing.wait(game, 30)
  game.click("bolt")
  @testing.look(game) |> ignore
  let battle = game.campaign.battle.unwrap()
  let before = battle.tick
  @testing.wait(game, 50)
  assert_eq(battle.tick - before, 10)
  game.click("cell_0_0")
  assert_true(battle.order is None)
  assert_true(game.notice.text().contains("敵がいません"))
  let foe = battle.living(Theirs)[0]
  let (column, row) = @sim.grid.place(foe.cell)
  game.click(cell_id(column, row))
  assert_true(battle.order is Some(Bolt))
  assert_true(game.aiming is None)
  @testing.look(game) |> ignore
}

///|
test "losing explains why, offers another formation, and can be retried" {
  let game = started()
  game.drag("shop_0", "cell_0_0")
  let mut rematched = false
  let mut battles = 0
  while game.screen.current() == Play {
    if game.news is Some(_) {
      game.click("news")
    }
    game.click("fight")
    battles += 1
    assert_true(battles < 30)
    game.watch()
    @testing.look(game) |> ignore
    if game.campaign.harm > 0 {
      assert_true(game.clues.length() > 0)
      if !rematched {
        rematched = true
        let round = game.campaign.round
        game.click("rematch")
        assert_eq(game.campaign.round, round)
        assert_true(game.campaign.phase == Prepare)
        continue
      }
    }
    game.click("proceed")
    @testing.wait(game, 1)
  }
  assert_true(rematched)
  assert_true(game.campaign.phase == Fallen)
  @testing.look(game) |> ignore
  assert_true(game.review().length() >= 2)
  game.click("retry")
  assert_true(game.screen.current() == Play)
  assert_eq((game.campaign.round, game.campaign.units.length()), (1, 0))
}

///|
test "every description is drawable and fits its place" {
  let kinds = [..@sim.recruits, @sim.Warlord]
  let long : Array[String] = []
  for kind in kinds {
    assert_true(@kit.text_width(kind_role(kind)) <= 118.0)
    @testing.fits(kind_detail(kind), 194.0, lines=5)
    long.push(kind_name(kind) + kind_role(kind) + kind_detail(kind))
  }
  let clues : Array[@sim.Clue] = [
    Nobody,
    OpenSlots(1),
    BackCut(Archer),
    Burned(3),
    Raked(3),
    FrontFell(Shield, 5),
    OrderUnused,
    TimedOut,
    Close(12),
    Savings(9),
    Outmatched,
  ]
  for clue in clues {
    long.push(clue_text(clue))
    @testing.fits(clue_text(clue), 916.0)
  }
  for feature in @sim.features {
    long.push(feature_title(feature) + feature_text(feature))
  }
  for
    theme in [
      @sim.Scouts,
      Pickets,
      Volley,
      Fire,
      Ambush,
      Rake,
      Wall,
      Frozen,
      March,
      Elite,
      Final,
    ] {
    @testing.fits(theme_advice(theme), 194.0, lines=5)
    long.push(theme_name(theme) + theme_advice(theme))
  }
  for bond in @sim.bonds {
    for level in 1..<=2 {
      assert_true(@kit.text_width(bond_effect(bond, level)) <= 136.0)
      long.push(bond_name(bond) + bond_effect(bond, level))
    }
  }
  for text in long {
    assert_eq((@kit.missing_glyphs(text), text), ("", text))
  }
}
