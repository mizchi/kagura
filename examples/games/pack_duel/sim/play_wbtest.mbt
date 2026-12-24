///|
/// An automatic player's timing: `skill` out of 100 braces stop the attack they
/// are meant for, the rest are over before it lands.
priv struct Hands {
  skill : Int32
  rng : @random.Rng
}

///|
fn Run::finish_fight(self : Run, hands : Hands) -> Unit {
  let duel = self.fight()
  let mut aim = -1
  while duel.winner is None {
    if duel.threat() is Some((left, _)) {
      if aim < 0 && left <= 100 && left > 60 {
        aim = if hands.rng.below(100) < hands.skill { 25 } else { 60 }
      }
      if left == aim {
        duel.brace() |> ignore
        aim = -1
      }
    }
    duel.step()
  }
  self.settle()
}

///|
/// Worth of a pack to someone who looks only at numbers per second.
fn worth(bag : Bag) -> Int32 {
  let rates = bag.rates()
  let mut extra = 0
  for piece in bag.pieces {
    match piece.kind {
      Mail => extra += 25 * piece.level
      Charm => extra += 20 * piece.level
      _ => ()
    }
    // Room left over is worth a little too.
    extra -= piece.cells().length()
  }
  rates.attack + (rates.shield + rates.heal) * 9 / 10 + extra
}

///|
/// Where a tool adds most: gain, turn and cell. With `blind`, the first place
/// it fits, whatever is next to it.
fn Run::best_place(
  self : Run,
  source : Source,
  blind : Bool,
) -> (Int32, Int32, Int32, Int32) {
  let mut best = (-9999, 0, 0, 0)
  guard self.held(source) is Some(held) else { return best }
  let now = worth(self.bag)
  for turn in 0..<held.kind.turns() {
    for y in 0..<self.bag.rows {
      for x in 0..<self.bag.columns {
        let attempt = self.attempt(source, turn, x, y)
        if attempt.outcome is (Put | Merged(_)) {
          let gain = worth(attempt.bag) - now
          if gain > best.0 && !(blind && best.0 > -9999) {
            best = (gain, turn, x, y)
          }
        }
      }
    }
  }
  best
}

///|
/// Buys what adds most per gold where it adds most, enlarges a full pack, and
/// redraws once. The blind one wants the same tools but ignores neighbors when
/// it puts them down.
fn Run::shop_sensibly(self : Run, blind~ : Bool = false) -> Unit {
  let mut going = true
  while going {
    going = false
    let mut best = (20, -1)
    for index, offer in self.offers {
      let price = offer.kind.spec().price
      if !offer.sold && price <= self.gold {
        let score = self.best_place(Card(index), false).0 * 10 / price
        if score > best.0 {
          best = (score, index)
        }
      }
    }
    if self.bag.free_cells() <= 1 && self.widen() {
      going = true
    } else if best.1 >= 0 {
      let card = Card(best.1)
      let (_, turn, x, y) = self.best_place(card, blind)
      self.place(card, turn, x, y) |> ignore
      going = true
    } else if self.free_reroll || self.gold >= 6 {
      going = self.reroll()
    }
  }
}

///|
/// Takes every card of a wanted kind, left to right, into the first free cells.
fn Run::shop_carelessly(self : Run, wanted : (Kind) -> Bool) -> Unit {
  for index, offer in self.offers {
    if wanted(offer.kind) &&
      !self.drop_anywhere(Card(index)) &&
      offer.kind.spec().price <= self.gold &&
      self.widen() {
      self.drop_anywhere(Card(index)) |> ignore
    }
  }
}

///|
fn Run::drop_anywhere(self : Run, source : Source) -> Bool {
  for y in 0..<self.bag.rows {
    for x in 0..<self.bag.columns {
      if self.attempt(source, 0, x, y).outcome is (Put | Merged(_)) {
        self.place(source, 0, x, y) |> ignore
        return true
      }
    }
  }
  false
}

///|
priv struct Tally {
  mut champions : Int32
  mut wins : Int32
  mut fights : Int32
  /// Losses that directly follow a loss.
  mut repeated : Int32
}

///|
let seeds : Int32 = 100

///|
fn tally(
  skill : Int32,
  shop : (Run) -> Unit,
  rules~ : Rules = Rules::standard(),
) -> Tally {
  let sum = { champions: 0, wins: 0, fights: 0, repeated: 0, }
  for seed in 1..<=seeds {
    let run = Run::new(seed, rules~)
    let hands = { skill, rng: @random.Rng::new(seed + 1000), }
    let mut lost = false
    while !(run.phase is (Champion | Beaten)) {
      shop(run)
      let before = run.losses
      run.finish_fight(hands)
      sum.fights += 1
      sum.repeated += (lost && run.losses > before).to_int()
      lost = run.losses > before
      run.next_shop()
    }
    sum.champions += (run.phase == Champion).to_int()
    sum.wins += run.wins
  }
  sum
}

///|
test "a player who arranges and braces usually wins" {
  let steady = tally(70, run => run.shop_sensibly())
  let expert = tally(100, run => run.shop_sensibly())
  assert_true(steady.champions >= 70 && steady.champions <= 95)
  assert_true(expert.champions >= steady.champions)
  // Eight wins in eight to ten fights.
  assert_true(steady.fights < seeds * 10)
}

///|
test "bracing and arranging each matter" {
  let half = tally(50, run => run.shop_sensibly())
  let still = tally(0, run => run.shop_sensibly())
  let blind = tally(50, run => run.shop_sensibly(blind=true))
  assert_true(still.champions + 25 <= half.champions)
  assert_true(blind.champions + 10 <= half.champions)
}

///|
test "careless play loses" {
  assert_eq(tally(70, _ => ()).wins, 0)
  for
    wanted in [
      _ => true,
      kind => kind == Sword,
      kind => kind == Dagger,
      kind => kind.spec().class == Guard,
    ] {
    assert_true(tally(70, run => run.shop_carelessly(wanted)).champions <= 10)
  }
}

///|
test "a rematch keeps one loss from becoming two" {
  let shop = (run : Run) => run.shop_sensibly()
  let standard = tally(70, shop)
  let marching = tally(70, shop, rules={ ..Rules::standard(), rematch: false, })
  assert_true(standard.repeated < marching.repeated)
  assert_true(standard.champions > marching.champions)
}

///|
test "the partner card helps a build come together" {
  let shop = (run : Run) => run.shop_sensibly()
  let standard = tally(0, shop)
  let random = tally(0, shop, rules={
    ..Rules::standard(),
    partner_card: false,
  })
  assert_true(standard.champions > random.champions)
}
