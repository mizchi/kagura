///|
/// Every string a state shows must be drawable; a missing glyph is a blank. The
/// hint has room for two lines, and an entry of the log for one.
fn check_text(game : Rogue) -> Unit raise {
  let canvas = @kit.Canvas::new()
  @kit.Game::draw(game, canvas)
  for text in canvas.texts() {
    assert_eq((@kit.missing_glyphs(text), text), ("", text))
  }
  let hint = game.hint().0
  assert_eq((@kit.wrap(hint, 674.0).length() <= 2, hint), (true, hint))
  for entry in game.log {
    let text = entry.text
    assert_eq((@kit.wrap(text, 696.0).length(), text), (1, text))
  }
}

///|
/// Click a button the way a player does: it has to be there and enabled.
fn Rogue::click(self : Rogue, id : String) -> Unit raise {
  let canvas = @kit.Canvas::new()
  @kit.Game::draw(self, canvas)
  let ready = canvas.spots().iter().any(spot => spot.id == id && spot.enabled)
  assert_eq((id, ready), (id, true))
  @kit.Game::step(self, @kit.Frame::clicking(id))
}

///|
fn Rogue::click_cell(self : Rogue, at : Int32) -> Unit {
  let (x, y) = self.center_of(at)
  @kit.Game::step(self, { ..@kit.Frame::clicking("board"), x, y, })
}

///|
fn Rogue::point_map(self : Rogue, at : Int32) -> Unit {
  let (x, y) = cell_place(at)
  @kit.Game::step(self, {
    ..@kit.Frame::clicking("map"),
    x: map_x + (x + 0.5) * map_cell,
    y: map_y + (y + 0.5) * map_cell,
  })
}

///|
/// Press a key the way the host does: a button that carries it is clicked.
fn Rogue::press(self : Rogue, key : @kit.Key) -> Unit {
  let canvas = @kit.Canvas::new()
  @kit.Game::draw(self, canvas)
  let button = canvas
    .spots()
    .iter()
    .find_first(spot => spot.enabled && spot.hotkey == Some(key))
  let id = if button is Some(spot) { spot.id } else { "" }
  @kit.Game::step(self, { ..@kit.Frame::typing(key), click: id, })
}

///|
fn Rogue::settle(self : Rogue) -> Unit {
  while self.auto != Still {
    @kit.Game::step(self, @kit.Frame::idle())
  }
}

///|
fn digit(number : Int32) -> @kit.Key {
  Char((number + '0').unsafe_to_char())
}

///|
/// The key that walks one cell this way, or hits whoever is there.
fn way_key(step : Int32) -> @kit.Key {
  let row = @sim.columns
  if step == -1 {
    Left
  } else if step == 1 {
    Right
  } else if step == -row {
    Up
  } else if step == row {
    Down
  } else if step == -row - 1 {
    Char('Q')
  } else if step == -row + 1 {
    Char('E')
  } else if step == row - 1 {
    Char('Z')
  } else {
    Char('C')
  }
}

///|
/// The neighbouring cell on the way to `to`, around everyone in between.
/// Someone out of sight is not known to be in the way.
fn Rogue::toward(self : Rogue, to : Int32) -> Int32 {
  let world = self.world
  let floor = world.floor()
  let blocked = at => world.lit[at] && floor.monster_at(at) is Some(_)
  let reach = floor.distances(to, at => {
    at == world.at || (floor.known[at] && !blocked(at))
  })
  let mut best = to
  let mut nearest = 10000
  for step in @sim.steps {
    let at = world.at + step
    if reach[at] >= 0 && reach[at] < nearest {
      best = at
      nearest = reach[at]
    }
  }
  best
}

///|
/// The keys a player who follows the hint would press now.
fn Rogue::heed(self : Rogue) -> Array[@kit.Key] {
  let world = self.world
  if world.perks > 0 {
    return [
      digit(
        if world.level % 3 == 0 {
          2
        } else if world.level == 4 {
          3
        } else {
          1
        },
      ),
    ]
  }
  let go = (to : Int32) => [way_key(self.toward(to) - world.at)]
  match self.advice {
    Fight(foe) =>
      if world.reaches(foe) && @sim.gap(foe.at, world.at) == 2 {
        [way_key((foe.at - world.at) / 2)]
      } else {
        go(foe.at)
      }
    Dodge(to) | Lane(to, _) | Flee(to, _) | Outwalk(to) => go(to)
    Hold => [Char('F')]
    UseStairs => [Char('V')]
    Use(slot, _) | Gamble(slot) | Try(slot) => [digit(slot_key(slot)), Enter]
    Rest => [Char('R')]
    Swap => [Char('T')]
    Vault(to) => go(to)
    Onward(_) => [Char('V')]
    Explore => [Space]
  }
}

///|
fn Rogue::obey(self : Rogue) -> Unit {
  for key in self.heed() {
    self.press(key)
    self.settle()
  }
}

///|
/// The same with nothing but the mouse.
fn Rogue::tap(self : Rogue) -> Unit raise {
  if self.world.perks > 0 {
    self.click("perk0")
    return
  }
  match self.advice {
    Fight(foe) => self.click_cell(foe.at)
    Dodge(to) | Lane(to, _) | Flee(to, _) | Outwalk(to) => self.click_cell(to)
    Hold => self.click("wait")
    UseStairs | Onward(_) => self.click("stairs")
    Use(slot, _) | Gamble(slot) | Try(slot) => {
      self.click("item\{slot}")
      self.click("use")
    }
    Rest => self.click("rest")
    Swap => self.click("swap")
    Vault(to) => self.point_map(to)
    Explore => self.click("explore")
  }
  self.settle()
}

///|
/// Play to the end by the hints. They must never send the player in circles or
/// into a refusal.
fn Rogue::follow(self : Rogue, play : (Rogue) -> Unit raise) -> Unit raise {
  let mut idle = 0
  while self.world.status == Playing {
    let before = (self.world.acts, self.world.perks)
    play(self)
    check_text(self)
    idle = if (self.world.acts, self.world.perks) == before {
      idle + 1
    } else {
      0
    }
    assert_eq((idle < 4, self.advise()), (true, self.advise()))
  }
}

///|
test "from the title to the first blow with the mouse alone" {
  let game = Rogue::new(seed=1)
  check_text(game)
  game.click("start")
  check_text(game)
  for _ in 0..<20 {
    if game.world.visible().length() > 0 {
      break
    }
    game.click("explore")
    game.settle()
    check_text(game)
  }
  let foe = game.world.visible()[0]
  for _ in 0..<20 {
    if foe.hp < foe.kind.stats().hp || game.world.perks > 0 {
      break
    }
    game.click_cell(foe.at)
    game.settle()
    check_text(game)
  }
  assert_true(foe.hp < foe.kind.stats().hp)
  assert_true(game.log.length() > 0)
}

///|
test "exploring stops when an enemy comes into view and does not start again" {
  for seed in 1..<=10 {
    let game = Rogue::new(seed~)
    game.click("start")
    for _ in 0..<40 {
      if game.world.foes().length() > 0 {
        break
      }
      game.click("explore")
      game.settle()
      if game.world.perks > 0 {
        game.click("perk0")
      }
    }
    if game.world.foes().length() > 0 {
      let acts = game.world.acts
      game.click("explore")
      assert_true(game.auto == Still)
      assert_eq(game.world.acts, acts)
      assert_true(game.notice.text().contains("見えている間"))
      check_text(game)
    }
  }
}

///|
test "an unknown item shows what it may be, and is named once used" {
  let game = Rogue::new(seed=1)
  game.click("start")
  game.click("explore")
  game.settle()
  assert_eq(game.world.pack.length(), 1)
  let effect = game.world.pack[0].effect
  assert_false(game.world.knows(effect))
  game.click("item0")
  check_text(game)
  assert_true(game.describe(0).length() >= 3)
  game.click("close")
  assert_eq(game.world.pack.length(), 1)
  game.click("item0")
  game.click("use")
  assert_true(game.world.knows(effect))
  assert_true(game.notice.text().contains(effect_name(effect)))
  check_text(game)
}

///|
test "the small map walks to a known place, and only there" {
  let game = Rogue::new(seed=1)
  game.click("start")
  let start = game.world.at
  game.click("explore")
  game.settle()
  assert_true(@sim.gap(game.world.at, start) > 1)
  game.point_map(start)
  game.settle()
  assert_eq(game.world.at, start)
  let turn = game.world.turn
  game.point_map(@sim.cell_at(38, 22))
  assert_eq(game.world.turn, turn)
  assert_true(game.notice.text().contains("まだ見ていない"))
}

///|
test "refusals say why" {
  let game = Rogue::new(seed=1)
  game.click("start")
  game.click("stairs")
  inspect(
    game.notice.text(),
    content="下り階段はまだ見つかっていません。「探索」で探せます。",
  )
  game.click_cell(@sim.cell_at(18, 9))
  inspect(
    game.notice.text(),
    content="まだ見ていない場所です。「探索」で調べられます。",
  )
  game.press(Char('5'))
  inspect(
    game.notice.text(),
    content="5番には何も入っていません。",
  )
  assert_eq(game.world.turn, 0)
}

///|
test "following the hints ends in the light or on a card that says why" {
  let mut won = 0
  for seed in 1..<=8 {
    let game = Rogue::new(seed~)
    game.click("start")
    game.follow(game => if seed % 2 == 0 { game.tap() } else { game.obey() })
    for _ in 0..<100 {
      @kit.Game::step(game, @kit.Frame::idle())
    }
    assert_true(game.screen.current() == Over)
    check_text(game)
    let review = game.review()
    if game.world.status == Won {
      won += 1
    } else {
      assert_true(
        review[0].contains("倒れ") || review[0].contains("倒され"),
      )
    }
    assert_true(review.iter().any(line => line.has_prefix("次は、")))
    game.click("notes")
    check_text(game)
    game.click("close")
    // What was seen stays; the character does not.
    let facts = game.world.knowledge.facts()
    game.click("retry")
    assert_true(game.screen.current() == Play)
    assert_eq(game.world.knowledge.facts(), facts)
    assert_eq((game.world.turn, game.world.level), (0, 1))
    check_text(game)
  }
  assert_true(won > 0)
}

///|
test "every explanation fits and can be drawn" {
  let game = Rogue::new(seed=1)
  let lessons : Array[Lesson] = [
    Potion,
    Scroll,
    Pack,
    Closed,
    Stairs,
    Wounds,
    Oil,
    ..@sim.monster_kinds.map(kind => Lesson::Meet(kind)),
  ]
  for known in [false, true] {
    for kind in @sim.monster_kinds {
      let record = game.world.knowledge.record(kind)
      record.met = if known { 12 } else { 0 }
      record.killed = 128
      record.worst = 21
      record.deaths = 3
      record.trait_seen = known
    }
    for lesson in lessons {
      game.lesson = lesson_text(lesson, game.world)
      check_text(game)
    }
    game.reading = true
    check_text(game)
    game.reading = false
  }
}
