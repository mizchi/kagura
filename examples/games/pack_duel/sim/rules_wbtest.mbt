///|
fn pack(tools : Array[(Kind, Int32, Int32, Int32, Int32)]) -> Bag {
  rival("test", 100, tools).bag
}

///|
test "every rival's pack is a legal one" {
  for step in rivals() {
    for rival in step {
      let taken : Array[(Int32, Int32)] = []
      for piece in rival.bag.pieces {
        assert_true(rival.bag.holds(piece))
        for cell in piece.cells() {
          assert_false(taken.contains(cell))
          taken.push(cell)
        }
      }
      assert_true(rival.bag.pieces.iter().any(piece => piece.kind.mighty()))
    }
  }
}

///|
test "turning keeps the order of cells" {
  debug_inspect(Kind::Sword.cells(1), content="[(1, 0), (0, 0)]")
  for kind in goods {
    assert_eq(kind.cells(0), kind.cells(4))
    let shape = kind.cells(0)
    for turn in 0..<4 {
      let cells = kind.cells(turn)
      assert_eq(cells.length(), shape.length())
      assert_true(cells.iter().all(cell => cell.0 >= 0 && cell.1 >= 0))
    }
  }
}

///|
test "a helper works on what it touches, and a second one counts half" {
  let bag = pack([
    (Dagger, 1, 1, 1, 0),
    (Whetstone, 2, 0, 1, 0),
    (Whetstone, 1, 1, 2, 0),
    // Touching at a corner only.
    (Whetstone, 3, 2, 2, 0),
  ])
  let links = bag.links()
  debug_inspect(links.map(link => link.amount), content="[4, 1]")
  assert_eq(bag.pieces[0].power(links).damage, 8)
}

///|
test "a flag wakes up at three weapons" {
  let two = pack([
    (Flag, 1, 1, 1, 0),
    (Dagger, 1, 1, 0, 0),
    (Dagger, 1, 0, 1, 0),
  ])
  assert_eq(two.links().length(), 0)
  let three = {
    ..two,
    pieces: [..two.pieces, { ..two.pieces[1], id: 9, x: 2, y: 2, }],
  }
  assert_eq(three.links().length(), 3)
}

///|
test "a brace stops a big attack and makes its owner stumble" {
  let duel = Duel::new(pack([]), 100, pack([(Hammer, 1, 0, 0, 0)]), 100)
  while duel.threat().unwrap().0 > 20 {
    duel.step()
  }
  assert_true(duel.brace())
  // One brace at a time.
  assert_false(duel.brace())
  for _ in 0..<30 {
    duel.step()
  }
  assert_eq(duel.mine.hp, 100)
  assert_eq(duel.mine.parried, 1)
  assert_true(duel.theirs.stopped > 60)
}

///|
test "a brace that ends too early is wasted" {
  let duel = Duel::new(pack([]), 100, pack([(Hammer, 1, 0, 0, 0)]), 100)
  while duel.threat().unwrap().0 > brace_ticks + 5 {
    duel.step()
  }
  duel.brace() |> ignore
  for _ in 0..<60 {
    duel.step()
  }
  assert_eq(duel.mine.hp, 74)
  assert_eq(duel.mine.braces, base_braces - 1)
}

///|
test "shields take hits, but not spears or venom" {
  let duel = Duel::new(pack([]), 100, pack([]), 100)
  let me = duel.mine
  me.shield = 10
  me.hurt(6, pierce=false) |> ignore
  assert_eq((me.shield, me.hp), (4, 100))
  me.hurt(6, pierce=true) |> ignore
  assert_eq((me.shield, me.hp), (4, 94))
  me.venom[0] = 3
  for _ in 0..<60 {
    duel.step()
  }
  assert_eq((me.shield, me.hp), (4, 91))
}

///|
test "every fight ends, even between shields" {
  let wall = pack([(Buckler, 3, 0, 0, 0), (Apple, 3, 1, 0, 0)])
  let duel = Duel::new(wall, 590, wall, 590)
  while duel.winner is None {
    duel.step()
  }
  assert_true(duel.clock < 60 * 60)
}

///|
test "the forecast is what the fight comes to" {
  for braced in [false, true] {
    let run = Run::new(1)
    run.place(Card(3), 0, 0, 0) |> ignore
    let outlook = run.outlook(run.bag)
    let outlook = if braced { outlook.braced } else { outlook.still }
    let duel = run.fight()
    while duel.winner is None {
      if braced && duel.threat() is Some((left, _)) && left < 20 {
        duel.brace() |> ignore
      }
      duel.step()
    }
    assert_eq(duel.clock, outlook.to_win.min(outlook.to_lose))
    assert_eq(duel.winner == Some(Mine), outlook.wins())
  }
}

///|
test "a card is paid for only when it is put down" {
  let run = Run::new(1)
  assert_true(run.attempt(Card(0), 0, 2, 0).outcome is Put)
  assert_eq(run.gold, start_gold)
  assert_true(run.place(Card(0), 0, 9, 9).outcome is Refused(_))
  assert_eq(run.gold, start_gold)
  run.place(Card(0), 0, 2, 0) |> ignore
  assert_eq(run.gold, start_gold - 2)
  assert_true(run.attempt(Card(0), 0, 0, 0).outcome is Refused(_))
  // Returned in the same shop, it costs nothing.
  assert_true(run.sell(1))
  assert_eq(run.gold, start_gold)
}

///|
test "putting a tool on others moves them to the shelf" {
  let run = Run::new(1)
  let attempt = run.place(Card(0), 0, 1, 1)
  assert_true(attempt.outcome is Swapped([0]))
  assert_eq(run.shelf[0].unwrap().kind, Sword)
  assert_eq(run.bag.pieces.length(), 1)
  assert_true(run.place(Own(0), 1, 0, 0).outcome is Put)
  assert_true(run.shelf[0] is None)
}

///|
test "equal tools join from the third match, up to three stars" {
  let run = Run::new(1)
  run.offers = Array::makei(5, _ => {
    kind: Sword,
    partner: false,
    sold: false,
  })
  run.gold = 100
  assert_true(run.attempt(Card(0), 0, 1, 0).outcome is Swapped(_))
  run.round = merge_since
  assert_true(run.place(Card(0), 0, 1, 0).outcome is Merged(2))
  assert_true(run.place(Card(1), 1, 1, 1).outcome is Merged(3))
  assert_true(run.attempt(Card(2), 0, 1, 0).outcome is Swapped(_))
  assert_eq(run.bag.pieces.length(), 1)
}

///|
test "a loss pays more, keeps the rival, and leaves something to buy" {
  let run = Run::new(1)
  run.gold = 0
  run.sell(0) |> ignore
  run.gold = 0
  let rival = run.rival().id
  let duel = run.fight()
  while duel.winner is None {
    duel.step()
  }
  run.settle()
  assert_eq((run.wins, run.losses, run.earned), (0, 1, income + recovery))
  run.next_shop()
  assert_eq(run.rival().id, rival)
  for offer in run.offers {
    assert_true(offer.kind.spec().price <= run.gold)
  }
}

///|
test "a new tool is on sale when it is announced" {
  for seed in 1..<=20 {
    let run = Run::new(seed)
    for round in 2..<=8 {
      run.round = round
      run.stock()
      for kind in run.news() {
        assert_true(run.offers.iter().any(offer => offer.kind == kind))
      }
    }
  }
}
