///|
/// The second battle with three guns, the crew and the power panel at hand.
fn in_battle(column : Int32) -> (ShipGame, @sim.Battle) raise {
  let pilot = Pilot::new(1, careful=true)
  let game = pilot.game
  for _ in 0..<4000 {
    if game.voyage.column == column &&
      game.screen.current() is Play &&
      !game.cutscenes.is_playing() &&
      game.voyage.battle is Some(battle) {
      return (game, battle)
    }
    pilot.act()
    game.wait(40)
  }
  fail("never got to column \{column}")
}

///|
test "from the title to the first win with the mouse alone" {
  let game = ShipGame::new(1)
  check_text(game)
  game.click("start")
  guard game.voyage.battle is Some(battle) else { fail("no battle") }
  // Nothing moves until a target is chosen.
  game.wait(120)
  assert_eq(battle.clock, 0)
  check_text(game)
  game.click("fire")
  assert_true(game.notice.text().contains("狙い"))
  game.click("foe_magazine")
  for _ in 0..<40 {
    game.wait(60)
    check_text(game)
    if battle.outcome != Fighting {
      break
    }
    if battle.ready_guns().length() > 0 {
      game.click("fire")
    }
  }
  assert_eq(battle.outcome, Won)
  // Within the first minute.
  assert_true(battle.clock < 3600)
  game.wait(110)
  check_text(game)
  assert_eq(game.voyage.stage, Choose)
  game.click("deal_0")
  assert_eq(game.voyage.ship.guns.length(), 2)
  assert_eq(game.voyage.stage, Chart)
  check_text(game)
  game.click("sail")
  assert_true(game.screen.current() is Teach)
  check_text(game)
  game.click("ready")
  assert_true(game.screen.current() is Play)
}

///|
test "a whole voyage can be played by pressing what is on screen" {
  let mut arrived = 0
  let hints : Array[String] = []
  for seed in 1..<=8 {
    let pilot = Pilot::new(seed, careful=true)
    pilot.play()
    check_text(pilot.game)
    hints.append(pilot.hints)
    if pilot.game.voyage.stage == Arrived {
      arrived += 1
    }
  }
  assert_true(arrived > 0)
  // Each kind of trouble was named when it came.
  for
    word in [
      "燃えて", "水が入って", "壊れて", "敵がいます", "魚雷が来ます",
    ] {
    if !hints.iter().any(hint => hint.contains(word)) {
      fail("no hint said \{word}")
    }
  }
}

///|
test "losing says what cost the most, and can be retried" {
  let pilot = Pilot::new(2, careful=false)
  let game = pilot.game
  pilot.play()
  assert_eq(game.voyage.stage, Sunk)
  check_text(game)
  let lines = game.review()
  assert_true(lines[2].contains("いちばん船体を減らしたのは"))
  let before = game.seed
  game.click("retry")
  assert_true(game.screen.current() is Play)
  assert_true(game.seed != before)
  assert_eq(game.voyage.ship.hull, @sim.start_hull)
  assert_eq(game.voyage.column, 0)
}

///|
test "orders can be given while time stands still" {
  let (game, battle) = in_battle(@sim.power_column)
  game.click("foe_guns")
  game.click("pause")
  let clock = battle.clock
  game.click("sailor_2")
  check_text(game)
  game.click("room_guns")
  assert_eq(battle.ship.crew[1].bound_for(), Guns)
  let power = battle.ship.room(Engine).power
  game.click("minus_guns")
  game.click("plus_engine")
  assert_eq(battle.ship.room(Engine).power, power + 1)
  game.click("foe_magazine")
  assert_eq(battle.target, Some(Magazine))
  game.wait(60)
  assert_eq(battle.clock, clock)
  game.click("pause")
  game.wait(10)
  assert_true(battle.clock > clock)
}

///|
test "refusals say why" {
  let (game, battle) = in_battle(@sim.power_column)
  game.click("foe_guns")
  game.click("room_sickbay")
  inspect(
    game.notice.text(),
    content="先に、送る乗員をクリックします。",
  )
  game.click("flee")
  inspect(
    game.notice.text(),
    content="まだ逃げる準備ができていません。機関に動力を入れると早くたまります。",
  )
  game.click("gun_1")
  inspect(game.notice.text(), content="まだ装填の途中です。")
  while battle.ship.power_problem(Guns) == "" {
    game.click("plus_guns")
  }
  game.click("plus_guns")
  assert_true(game.notice.text() != "" && game.notice.is_warning())
  check_text(game)
}

///|
test "fleeing is suggested only where its button is on screen" {
  for column in [@sim.crew_column, @sim.power_column] {
    let (game, battle) = in_battle(column)
    let ship = battle.ship
    // Take the hits without firing back, until there is reason and time to flee.
    game.click("foe_guns")
    while battle.outcome == Fighting &&
          (ship.hull * 4 > ship.max_hull || battle.escape_problem() != "") {
      game.wait(5)
    }
    assert_eq(battle.outcome, Fighting)
    check_text(game)
    let shown = @testing.offers(game, "flee")
    assert_eq(shown, column == @sim.power_column)
    assert_eq(game.hint().0.contains("「逃げる」"), shown)
  }
}

///|
test "every table of words can be drawn" {
  let game = ShipGame::new(1)
  let words : Array[String] = []
  let foes : Array[@sim.FoeKind] = [
    Skiff,
    Ironclad,
    Brander,
    Swift,
    Hooker,
    Flagship,
  ]
  for foe in foes {
    words.append([
      foe_name(foe),
      foe_advice(foe),
      place_summary(Sea(foe)),
      place_summary(Bounty(foe)),
    ])
    // The advice shares the hint bar with one more sentence.
    @testing.fits(
      foe_advice(foe) + "部屋を選ぶと始まります。",
      908.0,
    )
  }
  let places : Array[@sim.PlaceKind] = [Market, Rescue, Wreck, Inlet, Toll]
  for place in places {
    words.append([place_name(place), place_summary(place), place_story(place)])
  }
  for cause in @sim.causes {
    words.append([cause_name(cause), cause_advice(cause)])
  }
  for kind in @sim.gun_kinds {
    words.append([gun_name(kind), gun_trait(kind)])
    words.push(game.gain_text(Weapon(kind)))
    words.push(game.ware_effect(Cannon(kind)))
  }
  for column in 0..<@sim.columns {
    if lesson(column) is Some(lesson) {
      words.push(lesson.title)
      for step in lesson.steps {
        words.push(step.text)
        @testing.fits(step.text, 500.0, lines=3)
      }
    }
  }
  for word in words {
    assert_eq((@kit.missing_glyphs(word), word), ("", word))
  }
}
