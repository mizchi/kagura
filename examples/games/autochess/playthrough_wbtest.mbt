///|
/// Cells tried in turn: fighters across the front, archers and casters behind,
/// none of them side by side.
fn seats(kind : @sim.Kind) -> Array[(Int32, Int32)] {
  if kind.is_ranged() {
    [(0, 0), (1, 3), (1, 1), (0, 2), (2, 0), (2, 2)]
  } else {
    [(3, 1), (3, 2), (3, 0), (3, 3), (2, 1), (2, 2)]
  }
}

///|
fn price(unit : @sim.Recruit) -> Int32 {
  unit.kind.hp(unit.stars) + unit.kind.attack(unit.stars) * 12
}

///|
/// Put the unit in hand on the first free seat.
fn Autochess::seat(self : Autochess, kind : @sim.Kind) -> Unit {
  for at in seats(kind) {
    if self.campaign.at(Board(at.0, at.1)) is None {
      self.click(cell_id(at.0, at.1))
      return
    }
  }
}

///|
/// Spend like someone who follows the hints: merges first, then slots, then
/// whatever fills them.
fn Autochess::shop_by_clicks(self : Autochess) -> Unit {
  let campaign = self.campaign
  let reserve = if campaign.round >= 5 && campaign.round < 9 { 5 } else { 0 }
  let mut rolls = 0
  while true {
    let units = campaign.units.length()
    if campaign.open(Slots) &&
      campaign.slot_cost() is Some(cost) &&
      campaign.gold >= cost &&
      units >= campaign.slots {
      self.click("slot")
    }
    let wanted = Array::makei(@sim.shop_size, i => i).filter(i => {
      guard campaign.shop[i] is Some(kind) && campaign.buy_problem(i) == "" else {
        return false
      }
      let copies = campaign.copies(kind, 1)
      copies == 2 ||
      units < campaign.slots ||
      (
        campaign.gold - kind.stats().cost >= reserve &&
        (copies == 1 || units < campaign.slots + 2)
      )
    })
    if wanted.length() > 0 {
      wanted.sort_by((a, b) => {
        campaign.copies(campaign.shop[b].unwrap(), 1) -
        campaign.copies(campaign.shop[a].unwrap(), 1)
      })
      let kind = campaign.shop[wanted[0]].unwrap()
      self.click("shop_\{wanted[0]}")
      if self.held >= 0 {
        self.seat(kind)
      }
    } else if campaign.open(Reroll) && campaign.gold > reserve + 2 && rolls < 8 {
      rolls += 1
      self.click("reroll")
    } else {
      break
    }
  }
  // Better units on the bench trade places with the weakest on the board.
  while true {
    let bench = campaign.units.filter(unit => unit.place is Bench(_))
    guard bench.length() > 0 else { return }
    bench.sort_by((a, b) => price(b) - price(a))
    guard bench[0].place is Bench(slot) else { return }
    if campaign.fielded().length() < campaign.slots {
      self.click("bench_\{slot}")
      self.seat(bench[0].kind)
      continue
    }
    let board = campaign
      .fielded()
      .filter(unit => unit.kind.is_ranged() == bench[0].kind.is_ranged())
    board.sort_by((a, b) => price(a) - price(b))
    guard board.length() > 0 &&
      price(board[0]) < price(bench[0]) &&
      board[0].place is Board(column, row) else {
      return
    }
    self.drag("bench_\{slot}", cell_id(column, row))
  }
}

///|
/// Drop the bolt where it catches most, once the lines have met.
fn Autochess::strike(self : Autochess) -> Unit {
  guard self.campaign.battle is Some(battle) &&
    self.campaign.open(Orders) &&
    battle.order is None &&
    battle.tick >= 100 else {
    return
  }
  let mut best = (0, 0)
  for cell in 0..<@sim.grid.size() {
    let count = battle.order_targets(Bolt, cell).length()
    if count > best.1 {
      best = (cell, count)
    }
  }
  if best.1 >= 3 || (best.1 > 0 && battle.tick > 360) {
    let (column, row) = @sim.grid.place(best.0)
    self.click("bolt")
    self.click(cell_id(column, row))
  }
}

///|
/// Play a run with the pointer only, looking at every screen on the way.
fn Autochess::play_by_clicks(self : Autochess) -> Unit raise {
  let mut battles = 0
  while self.screen.current() == Play {
    @testing.look(self) |> ignore
    if self.news is Some(_) {
      self.click("news")
    }
    self.shop_by_clicks()
    @testing.look(self) |> ignore
    @testing.fits(self.hint(), 916.0)
    let (first, second) = self.money_advice(0, self.campaign.gold)
    assert_true(@kit.text_width(first) <= side_w - 20.0)
    assert_true(@kit.text_width(second) <= side_w - 20.0)
    self.click("fight")
    assert_true(self.campaign.phase == Fight)
    battles += 1
    assert_true(battles < 40)
    while self.campaign.phase == Fight {
      @testing.wait(self, 10)
      self.strike()
    }
    @testing.wait(self, report_delay + 2)
    @testing.look(self) |> ignore
    self.click("proceed")
    @testing.wait(self, 1)
  }
  @testing.look(self) |> ignore
}

///|
test "whole runs are played with the pointer alone, some to the end" {
  let mut cleared = 0
  for seed in 1..<=8 {
    let game = started()
    game.campaign = @sim.Campaign::new(seed)
    game.play_by_clicks()
    if game.campaign.phase == Cleared {
      cleared += 1
      assert_eq(game.known.length(), @sim.features.length())
    }
  }
  assert_true(cleared > 0)
}
