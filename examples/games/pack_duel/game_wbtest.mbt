///|
/// Every string a state shows must be drawable; a missing glyph is a blank.
fn PackDuel::check_text(self : PackDuel) -> Unit raise {
  let canvas = @kit.Canvas::new()
  @kit.Game::draw(self, canvas)
  for text in canvas.texts() {
    assert_eq((@kit.missing_glyphs(text), text), ("", text))
  }
}

///|
/// Plays with clicks and keys only, and keeps them in the script format of the
/// headless player.
priv struct Hand {
  game : PackDuel
  script : Array[String]
  mut idle : Int32
}

///|
fn Hand::new(seed : Int32) -> Hand {
  { game: PackDuel::new(seed), script: [], idle: 0, }
}

///|
fn Hand::write(self : Hand, line : String) -> Unit {
  if self.idle > 0 {
    self.script.push("wait \{self.idle}")
    self.idle = 0
  }
  if line != "" {
    self.script.push(line)
  }
}

///|
fn Hand::click(self : Hand, id : String) -> Unit raise {
  let canvas = @kit.Canvas::new()
  @kit.Game::draw(self.game, canvas)
  assert_true(
    canvas.spots().iter().any(spot => spot.id == id && spot.enabled),
    msg="\{id} cannot be clicked",
  )
  self.write("click \{id}")
  @kit.Game::step(self.game, @kit.Frame::clicking(id))
  @kit.Game::step(self.game, {
    ..@kit.Frame::idle(),
    hover: id,
    released: true,
  })
}

///|
fn Hand::wait(self : Hand) -> Unit {
  self.idle += 1
  @kit.Game::step(self.game, @kit.Frame::idle())
}

///|
/// Attack and staying power of a pack, in one number.
fn worth(bag : @sim.Bag) -> Int32 {
  let rates = bag.rates()
  rates.attack + (rates.shield + rates.heal) * 9 / 10
}

///|
/// Put the card where it adds most. False when it adds nothing.
fn Hand::buy(self : Hand, index : Int32) -> Bool raise {
  let run = self.game.run
  guard run.shortage(Card(index)) == 0 && run.held(Card(index)) is Some(card) else {
    return false
  }
  let mut best = (worth(run.bag), -1, 0, 0)
  for turn in 0..<card.kind.turns() {
    for y in 0..<run.bag.rows {
      for x in 0..<run.bag.columns {
        let attempt = run.attempt(Card(index), turn, x, y)
        if attempt.outcome is (Put | Merged(_)) && worth(attempt.bag) > best.0 {
          best = (worth(attempt.bag), turn, x, y)
        }
      }
    }
  }
  let (_, turn, x, y) = best
  guard turn >= 0 else { return false }
  self.click("offer_\{index}")
  for _ in 0..<turn {
    self.click("turn")
  }
  let (dx, dy) = card.kind.cells(turn)[0]
  self.click("cell_\{x + dx}_\{y + dy}")
  true
}

///|
fn Hand::shop(self : Hand) -> Unit raise {
  let run = self.game.run
  let mut going = true
  while going {
    going = false
    if run.bag.free_cells() <= 1 && run.widen_problem() == "" {
      self.click("widen")
      going = true
      continue
    }
    for index in 0..<@sim.offer_count {
      going = self.buy(index) || going
    }
    if !going && run.free_reroll {
      self.click("reroll")
      going = true
    }
  }
}

///|
/// Brace against every big attack while braces last, and wait for the report.
fn Hand::duel(self : Hand) -> Unit raise {
  self.click("fight")
  self.game.check_text()
  while self.game.screen.current() == Fight {
    if self.game.run.duel is Some(duel) &&
      duel.winner is None &&
      duel.mine.braces > 0 &&
      duel.mine.braced == 0 &&
      duel.threat() is Some((left, _)) &&
      left <= 24 {
      self.click("brace")
    } else {
      self.wait()
    }
  }
  self.game.check_text()
}

///|
test "from the title through the first win with clicks alone" {
  let hand = Hand::new(1)
  let game = hand.game
  game.check_text()
  hand.click("start")
  game.check_text()
  let slow = game.outlook.still.to_win
  hand.click("offer_0")
  game.check_text()
  hand.click("cell_2_0")
  assert_eq(game.run.bag.links().length(), 1)
  assert_true(game.outlook.still.to_win < slow)
  hand.click("offer_3")
  hand.click("cell_0_0")
  assert_eq(game.run.gold, 0)
  game.check_text()
  hand.click("fight")
  // The clock waits for the first brace, however long that takes.
  for _ in 0..<2000 {
    hand.wait()
  }
  assert_true(game.lesson)
  game.check_text()
  hand.click("brace")
  for _ in 0..<50 {
    hand.wait()
  }
  assert_true(game.notice.text().contains("止めました"))
  while game.screen.current() == Fight {
    hand.wait()
  }
  game.check_text()
  assert_eq(game.run.wins, 1)
  hand.click("next")
  assert_true(game.screen.current() == Shop)
  assert_eq(game.run.round, 2)
  game.check_text()
}

///|
test "a drag places a tool like two clicks do" {
  let game = PackDuel::new(1)
  @kit.Game::step(game, @kit.Frame::clicking("start"))
  @kit.Game::step(game, @kit.Frame::clicking("offer_0"))
  @kit.Game::step(game, { ..@kit.Frame::idle(), hover: "cell_2_0", down: true, })
  assert_true(game.preview is Some({ attempt: { outcome: Put, .. }, .. }))
  @kit.Game::step(game, {
    ..@kit.Frame::idle(),
    hover: "cell_2_0",
    drop: "cell_2_0",
    released: true,
  })
  assert_true(game.held is None)
  assert_eq(game.run.bag.pieces.length(), 2)
}

///|
test "a brace that comes too early is explained" {
  let hand = Hand::new(1)
  let game = hand.game
  hand.click("start")
  hand.click("fight")
  hand.click("brace")
  for _ in 0..<60 {
    hand.wait()
  }
  assert_true(game.notice.text().contains("早すぎました"))
  assert_true(game.notice.text() != "")
  game.check_text()
}

///|
test "a tool can be moved, swapped, shelved and sold" {
  let hand = Hand::new(1)
  let game = hand.game
  hand.click("start")
  hand.click("offer_1")
  // The sword gives way and stays in hand.
  hand.click("cell_1_0")
  assert_true(game.held is Some({ source: Own(0), .. }))
  game.check_text()
  hand.click("shelf_4")
  assert_true(game.held is None)
  hand.click("cell_1_0")
  hand.click("cell_0_2")
  assert_true(game.run.bag.at(0, 2) is Some({ kind: Dagger, .. }))
  hand.click("shelf_4")
  let gold = game.run.gold
  hand.click("sell")
  assert_true(game.run.gold > gold)
}

///|
test "refusals say why" {
  let hand = Hand::new(1)
  let game = hand.game
  hand.click("start")
  hand.click("offer_3")
  hand.click("cell_0_2")
  inspect(game.notice.text(), content="袋からはみ出します。")
  hand.click("cell_0_0")
  hand.click("offer_1")
  inspect(
    game.notice.text(),
    content="あと 1 ゴールド足りません。持っている道具を売ることもできます。",
  )
}

///|
test "a whole run by clicks ends in a win" {
  let hand = Hand::new(3)
  let game = hand.game
  hand.click("start")
  while game.screen.current() != Over {
    hand.shop()
    game.check_text()
    hand.duel()
    hand.click("next")
  }
  game.check_text()
  assert_true(game.run.phase == Champion)
}

///|
test "losing names the rival and a new run starts clean" {
  let hand = Hand::new(1)
  let game = hand.game
  hand.click("start")
  while game.screen.current() != Over {
    hand.click("fight")
    while game.screen.current() == Fight {
      if game.lesson {
        hand.click("brace")
      }
      hand.wait()
    }
    game.check_text()
    hand.click("next")
  }
  game.check_text()
  assert_eq(game.run.losses, @sim.losses_allowed)
  inspect(game.review()[0], content="最後の相手は見習いでした。")
  hand.click("retry")
  assert_true(game.screen.current() == Shop)
  assert_eq((game.run.losses, game.run.round), (0, 1))
}

///|
test "every tool, rival and news line is drawable" {
  let lines : Array[String] = []
  for kind in [..@sim.goods, Hammer, Cauldron, Chain] {
    lines.append([
      kind_name(kind),
      offer_line(kind),
      news_line(kind),
      trait_line(kind, 3),
    ])
    assert_true(@kit.text_width(offer_line(kind)) <= 112.0)
    // Two lines beside the icon; see draw_news.
    assert_true(@kit.wrap(news_line(kind), 260.0).length() <= 2)
  }
  for step in @sim.rivals() {
    for rival in step {
      let { name, advice, .. } = face(rival.id)
      lines.append([name, advice])
      assert_true(@kit.wrap(advice, 284.0).length() <= 2)
    }
  }
  for line in lines {
    assert_eq((@kit.missing_glyphs(line), line), ("", line))
  }
}
