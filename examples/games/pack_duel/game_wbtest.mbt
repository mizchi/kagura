///|
/// Press a spot the player could press, and let go over it.
fn PackDuel::click(self : PackDuel, id : String) -> Unit raise {
  @testing.press(self, id)
  @kit.Game::step(self, { ..@kit.Frame::idle(), hover: id, released: true, })
}

///|
/// Attack and staying power of a pack, in one number.
fn worth(bag : @sim.Bag) -> Int32 {
  let rates = bag.rates()
  rates.attack + (rates.shield + rates.heal) * 9 / 10
}

///|
/// Put the card where it adds most. False when it adds nothing.
fn PackDuel::buy(self : PackDuel, index : Int32) -> Bool raise {
  let run = self.run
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
fn PackDuel::shop(self : PackDuel) -> Unit raise {
  let run = self.run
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
fn PackDuel::duel(self : PackDuel) -> Unit raise {
  self.click("fight")
  @testing.look(self) |> ignore
  while self.screen.current() == Fight {
    if self.run.duel is Some(duel) &&
      duel.winner is None &&
      duel.mine.braces > 0 &&
      duel.mine.braced == 0 &&
      duel.threat() is Some((left, _)) &&
      left <= 24 {
      self.click("brace")
    } else {
      @testing.wait(self, 1)
    }
  }
  @testing.look(self) |> ignore
}

///|
test "from the title through the first win with clicks alone" {
  let game = PackDuel::new(1)
  @testing.look(game) |> ignore
  game.click("start")
  @testing.look(game) |> ignore
  let slow = game.outlook.still.to_win
  game.click("offer_0")
  @testing.look(game) |> ignore
  game.click("cell_2_0")
  assert_eq(game.run.bag.links().length(), 1)
  assert_true(game.outlook.still.to_win < slow)
  game.click("offer_3")
  game.click("cell_0_0")
  assert_eq(game.run.gold, 0)
  @testing.look(game) |> ignore
  game.click("fight")
  // The clock waits for the first brace, however long that takes.
  @testing.wait(game, 2000)
  assert_true(game.lesson)
  @testing.look(game) |> ignore
  game.click("brace")
  @testing.wait(game, 50)
  assert_true(game.notice.text().contains("止めました"))
  while game.screen.current() == Fight {
    @testing.wait(game, 1)
  }
  @testing.look(game) |> ignore
  assert_eq(game.run.wins, 1)
  game.click("next")
  assert_true(game.screen.current() == Shop)
  assert_eq(game.run.round, 2)
  @testing.look(game) |> ignore
}

///|
test "a drag places a tool like two clicks do" {
  let game = PackDuel::new(1)
  @testing.press(game, "start")
  @testing.press(game, "offer_0")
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
  let game = PackDuel::new(1)
  game.click("start")
  game.click("fight")
  game.click("brace")
  @testing.wait(game, 60)
  assert_true(game.notice.text().contains("早すぎました"))
  assert_true(game.notice.text() != "")
  @testing.look(game) |> ignore
}

///|
test "a tool can be moved, swapped, shelved and sold" {
  let game = PackDuel::new(1)
  game.click("start")
  game.click("offer_1")
  // The sword gives way and stays in hand.
  game.click("cell_1_0")
  assert_true(game.held is Some({ source: Own(0), .. }))
  @testing.look(game) |> ignore
  game.click("shelf_4")
  assert_true(game.held is None)
  game.click("cell_1_0")
  game.click("cell_0_2")
  assert_true(game.run.bag.at(0, 2) is Some({ kind: Dagger, .. }))
  game.click("shelf_4")
  let gold = game.run.gold
  game.click("sell")
  assert_true(game.run.gold > gold)
}

///|
test "refusals say why" {
  let game = PackDuel::new(1)
  game.click("start")
  game.click("offer_3")
  game.click("cell_0_2")
  inspect(game.notice.text(), content="袋からはみ出します。")
  game.click("cell_0_0")
  game.click("offer_1")
  inspect(
    game.notice.text(),
    content="あと 1 ゴールド足りません。持っている道具を売ることもできます。",
  )
}

///|
test "a whole run by clicks ends in a win" {
  let game = PackDuel::new(3)
  game.click("start")
  while game.screen.current() != Over {
    game.shop()
    @testing.look(game) |> ignore
    game.duel()
    game.click("next")
  }
  @testing.look(game) |> ignore
  assert_true(game.run.phase == Champion)
}

///|
test "losing names the rival and a new run starts clean" {
  let game = PackDuel::new(1)
  game.click("start")
  while game.screen.current() != Over {
    game.click("fight")
    while game.screen.current() == Fight {
      if game.lesson {
        game.click("brace")
      }
      @testing.wait(game, 1)
    }
    @testing.look(game) |> ignore
    game.click("next")
  }
  @testing.look(game) |> ignore
  assert_eq(game.run.losses, @sim.losses_allowed)
  inspect(game.review()[0], content="最後の相手は見習いでした。")
  game.click("retry")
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
    @testing.fits(news_line(kind), 260.0)
  }
  for step in @sim.rivals() {
    for rival in step {
      let { name, advice, .. } = face(rival.id)
      lines.append([name, advice])
      @testing.fits(advice, 284.0)
    }
  }
  for line in lines {
    assert_eq((@kit.missing_glyphs(line), line), ("", line))
  }
}
