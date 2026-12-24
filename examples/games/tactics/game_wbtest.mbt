///|
/// Every string a state shows must be drawable: a missing glyph is a blank.
fn check_text(game : Tactics) -> Unit raise {
  let canvas = @kit.Canvas::new()
  @kit.Game::draw(game, canvas)
  for text in canvas.texts() {
    assert_eq((@kit.missing_glyphs(text), text), ("", text))
  }
  assert_true(@kit.wrap(game.hint(), hint_width).length() <= 2)
  if game.notice.text() != "" {
    assert_true(@kit.wrap(game.notice.text(), hint_width).length() <= 2)
  }
}

///|
/// Text width inside the hint bar.
let hint_width : Double = 684.0

///|
fn Tactics::click(self : Tactics, id : String) -> Unit {
  @kit.Game::step(self, @kit.Frame::clicking(id))
}

///|
/// The page picks a new seed every visit; tests want the same battle again.
fn Tactics::reseed(self : Tactics, seed : Int32) -> Unit {
  self.world = @sim.World::new(
    @sim.stages[self.stage],
    first=self.first,
    aid=self.aid,
    seed~,
  )
  self.reel.reset(self.world)
}

///|
/// Let the replay run until the player can act or the battle is over.
fn Tactics::settle(self : Tactics) -> Unit raise {
  for _ in 0..<20000 {
    if self.screen.current() != Play ||
      (
        self.world.turn == Blue &&
        !self.reel.busy() &&
        self.world.winner is None
      ) {
      return
    }
    @kit.Game::step(self, @kit.Frame::idle())
    // The enemy's turn has no blank moments: something is always being shown.
    assert_true(
      self.screen.current() != Play ||
      self.world.turn == Blue ||
      self.world.winner is Some(_) ||
      self.reel.busy(),
    )
  }
  fail("the battle never came back to the player")
}

///|
/// A plain player with nothing but the mouse: hit what is in reach, weakest
/// first, capture what is near, otherwise walk toward the enemy.
fn Tactics::play_turn(self : Tactics) -> Unit raise {
  for unit in self.ready() {
    self.settle()
    if self.screen.current() != Play || self.world.winner is Some(_) {
      return
    }
    self.click(cell_id(unit.cell))
    guard self.focus is Picked(_, reach) else { fail("not picked up") }
    check_text(self)
    let foes = self.world
      .army(Red)
      .filter(foe => self.approach(unit, reach, foe) is Some(_))
    foes.sort_by((a, b) => a.hp - b.hp)
    let place = reach.cells
      .iter()
      .find_first(cell => self.world.can_capture(unit, cell))
    if foes.get(0) is Some(foe) {
      self.click(cell_id(foe.cell))
      check_text(self)
      self.click("attack")
    } else if place is Some(cell) {
      self.click(cell_id(cell))
      check_text(self)
      self.click("capture")
    } else {
      let goal = self.world.army(Red)[0].cell
      let mut best = unit.cell
      for cell in reach.cells {
        if self.world.distance(cell, goal) < self.world.distance(best, goal) {
          best = cell
        }
      }
      self.click(cell_id(best))
      check_text(self)
      self.click("wait")
    }
    assert_true(unit.done || self.world.winner is Some(_))
    check_text(self)
  }
}

///|
test "from the title to a win and the next map with the mouse alone" {
  let game = Tactics::new()
  check_text(game)
  game.click("start")
  game.reseed(1)
  game.settle()
  check_text(game)
  for _ in 0..<10 {
    game.play_turn()
    game.settle()
    if game.screen.current() == Over {
      break
    }
    game.click("end")
    game.settle()
  }
  assert_true(game.screen.current() == Over)
  assert_true(game.won())
  check_text(game)
  game.click("next")
  assert_true(game.screen.current() == Briefing)
  assert_eq(game.stage, 1)
  check_text(game)
  game.click("second")
  game.settle()
  assert_true(game.screen.current() == Play)
  // Moving second comes with the extra infantry.
  assert_eq(game.world.army(Blue).length(), @sim.stages[1].blue.length() + 1)
}

///|
/// End every turn at once until the battle is lost.
fn Tactics::idle_away(self : Tactics) -> Unit raise {
  for _ in 0..<12 {
    self.settle()
    if self.screen.current() == Over {
      break
    }
    check_text(self)
    self.click("end")
    // Units are left to move, so it asks once more.
    assert_true(self.leaving)
    check_text(self)
    self.click("end")
  }
  assert_true(self.screen.current() == Over)
  assert_false(self.won())
  check_text(self)
}

///|
test "doing nothing loses, and the retry offers help" {
  for stage in 0..<@sim.stages.length() {
    let game = Tactics::new()
    game.go_to(stage)
    if stage > 0 {
      check_text(game)
      game.click("first")
    }
    game.reseed(1)
    game.idle_away()
    let army = @sim.stages[stage].blue.length()
    game.click("retry")
    assert_eq(game.world.army(Blue).length(), army)
    game.idle_away()
    game.click("next")
    assert_eq(game.world.army(Blue).length(), army + 1)
    check_text(game)
  }
}

///|
test "a tried move can be taken back" {
  let game = Tactics::new()
  game.click("start")
  game.settle()
  let unit = game.world.army(Blue)[1]
  let from = unit.cell
  game.click(cell_id(from))
  game.click(cell_id(from - 1))
  // Own units stand there: refused, still in hand.
  assert_true(game.focus is Picked(_, _))
  game.click(cell_id(from + 1))
  assert_true(game.focus is Placed(_, _, _, _))
  // Neither the turn nor another unit slips past an open order.
  game.click("end")
  assert_eq(game.world.turn, Blue)
  @kit.Game::step(game, { ..@kit.Frame::idle(), cancel: true, })
  assert_true(game.focus is Picked(_, _))
  assert_eq((unit.cell, unit.done), (from, false))
  assert_true(
    game.reel.find(unit.id) is Some(actor) &&
    game.world.cell_at(actor.x.to_int(), actor.y.to_int()) == from,
  )
  @kit.Game::step(game, { ..@kit.Frame::idle(), cancel: true, })
  assert_true(game.focus is Nothing)
}

///|
test "a factory sells what the funds allow and says why not otherwise" {
  let game = Tactics::new()
  game.go_to(1)
  game.click("first")
  game.settle()
  let factory = game.world.terrain.search(Factory).unwrap()
  // The first factory on the map is the player's.
  assert_eq(game.world.owners[factory], Some(Blue))
  game.click(cell_id(factory))
  check_text(game)
  assert_true(game.focus is Shop(_))
  game.click("build_tank")
  assert_true(game.notice.text().contains("資金が足りません"))
  check_text(game)
  game.click("build_infantry")
  assert_true(game.world.unit_at(factory) is Some(_))
  check_text(game)
}

///|
test "the replay ends on the same board as the rules" {
  let game = Tactics::new()
  game.go_to(2)
  game.click("first")
  game.reseed(1)
  for _ in 0..<4 {
    game.settle()
    game.play_turn()
    game.settle()
    if game.screen.current() != Play {
      break
    }
    for unit in game.world.units {
      guard game.reel.find(unit.id) is Some(actor) else { fail("not drawn") }
      let cell = game.world.cell_at(actor.x.to_int(), actor.y.to_int())
      assert_eq((cell, actor.hp), (unit.cell, unit.hp))
    }
    assert_eq(game.reel.actors.length(), game.world.units.length())
    assert_eq(game.reel.owners, game.world.owners)
    assert_eq(game.reel.claims, game.world.claims)
    game.click("end")
  }
}

///|
test "every unit and piece of ground is explained in words the font has" {
  for kind in @sim.unit_kinds {
    inspect(
      @kit.missing_glyphs(unit_name(kind) + unit_trait(kind) + unit_use(kind)),
      content="",
    )
    for line in unit_trait(kind).split("\n") {
      assert_true(@kit.text_width(line.to_owned()) <= panel_w - 24.0)
    }
  }
  let grounds : Array[@sim.Terrain] = [
    Plain,
    Forest,
    Mountain,
    River,
    Bridge,
    House,
    Factory,
    Base,
  ]
  for ground in grounds {
    inspect(
      @kit.missing_glyphs(terrain_name(ground) + terrain_note(ground)),
      content="",
    )
    for line in terrain_note(ground).split("\n") {
      assert_true(@kit.text_width(line.to_owned()) <= panel_w - 24.0)
    }
  }
}
