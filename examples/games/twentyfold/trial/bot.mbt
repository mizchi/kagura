///|
/// How a simulated player goes about a run.
#derive(Eq)
priv enum Plan {
  /// Looks for pairs and shared traits, equips the best heroes, and saves a
  /// little gold.
  Sensible
  /// Buys whatever comes first and never opens the bag.
  Careless
  /// Fights on with the two first heroes.
  Idle
}

///|
priv struct Result {
  won : Bool
  progress : Int32
  rank : Int32
  /// Seconds of battle, and how many battles were cut off at the time limit.
  seconds : Int32
  timeouts : Int32
  battles : Int32
  /// Battle results by floor and place: (fought, won).
  fought : Array[Int32]
  beaten : Array[Int32]
}

///|
/// Play a whole run. `watch` sees it at every stop, again before a battle
/// begins, and once it is over.
fn play(
  seed : Int32,
  difficulty : Int32,
  plan : Plan,
  watch~ : (@sim.Run) -> Unit = _ => (),
) -> Result {
  let run = @sim.Run::new(seed, difficulty~)
  let rng = @random.Rng::new(seed * 7 + 1)
  let mut seconds = 0
  let mut timeouts = 0
  let mut battles = 0
  let fought = Array::make(9, 0)
  let beaten = Array::make(9, 0)
  let mut tries = 0
  while !(run.stage is Ended(_)) && tries < 400 {
    tries += 1
    watch(run)
    match run.stage {
      Embark(_) => run.embark(rng.below(3))
      Road => {
        let paths = run.paths()
        run.visit(pick_path(run, paths, plan, rng)) |> ignore
      }
      Prepare(foes) => {
        match plan {
          Sensible => prepare_well(run)
          Careless => prepare_badly(run, rng)
          Idle => ()
        }
        watch(run)
        if run.begin() is Some(battle) {
          battle.finish() |> ignore
          seconds += battle.tick / 60
          timeouts += battle.timed_out.to_int()
          battles += 1
          let slot = run.floor * 3 +
            (match foes.place {
              Elite => 1
              Boss => 2
              _ => 0
            })
          fought[slot] += 1
          if battle.outcome == Some(Won) {
            beaten[slot] += 1
          }
          run.conclude(battle)
        }
      }
      Spoils([front, ..]) =>
        run.take(pick_prize(run, front.offers, plan, rng)) |> ignore
      Spoils([]) => abort("nothing to choose")
      Camp => run.spend_evening(if run.fate < 16 { 0 } else { 1 }) |> ignore
      Happen(event) => {
        let count = @sim.happenings[event].choices.length()
        let index = if plan == Sensible {
          best_choice(run, @sim.happenings[event])
        } else {
          rng.below(count)
        }
        if !run.choose(index, inspired=run.inspiration > 0) {
          run.choose(count - 1) |> ignore
        }
      }
      Told(_) => run.leave()
      Trade(_) => {
        if plan == Sensible {
          run.trade(3) |> ignore
          run.trade(0) |> ignore
        }
        run.leave()
      }
      Ended(_) => ()
    }
  }
  if run.stage is Ended(_) {
    watch(run)
  }
  {
    won: run.stage is Ended(true),
    progress: run.progress(),
    rank: run.rank,
    seconds,
    timeouts,
    battles,
    fought,
    beaten,
  }
}

///|
fn pick_path(
  run : @sim.Run,
  paths : Array[Int32],
  plan : Plan,
  rng : @random.Rng,
) -> Int32 {
  if plan != Sensible {
    return rng.pick(paths)
  }
  let mut best = paths[0]
  let mut most = -1
  for path in paths {
    let score = match run.nodes[path].place {
      Elite => if run.fate > 12 { 6 } else { 1 }
      Treasure => 7
      Merchant => if run.gold >= 20 { 6 } else { 2 }
      Event => 4
      Fight => 5
      _ => 3
    }
    if score > most {
      most = score
      best = path
    }
  }
  best
}

///|
fn pick_prize(
  run : @sim.Run,
  offers : Array[@sim.Prize],
  plan : Plan,
  rng : @random.Rng,
) -> Int32 {
  if plan != Sensible {
    return rng.below(offers.length())
  }
  let mut best = 0
  let mut most = -1
  for index, offer in offers {
    let score = match offer {
      Relic(_) => 9
      Item(item) => if item >= @sim.rune_count { 10 } else { 7 }
      Recruit(kind, _) => if run.copies(kind, 1) >= 1 { 8 } else { 3 }
      Gold(_) => 5
      Xp(_) => 5
      Fate(_) => if run.fate < 10 { 8 } else { 2 }
      _ => 4
    }
    if score > most {
      most = score
      best = index
    }
  }
  best
}

///|
fn best_choice(run : @sim.Run, event : @sim.Happening) -> Int32 {
  let mut best = event.choices.length() - 1
  let mut most = 3
  for index, choice in event.choices {
    if choice.check is Some((ability, against)) && run.affords(choice) {
      let margin = run.knack(ability) + 21 - against
      if margin >= 12 && margin > most {
        most = margin
        best = index
      }
    }
  }
  best
}

///|
fn prepare_badly(run : @sim.Run, rng : @random.Rng) -> Unit {
  for slot in 0..<run.shop.length() {
    if rng.percent(60) {
      run.buy(slot) |> ignore
    }
  }
  if rng.percent(30) {
    run.learn() |> ignore
  }
  if rng.percent(30) {
    run.reroll() |> ignore
    run.buy(0) |> ignore
  }
}

///|
/// What a hero adds to this party: its price and stars, and the traits it
/// shares with the others.
fn value(run : @sim.Run, kind : Int32, stars : Int32) -> Int32 {
  let nature = @sim.roster[kind]
  let counts = @sim.count_traits(run.party.map(hero => hero.kind))
  let mut shared = 0
  for item in nature.traits {
    shared += (counts[item.index()] - 1).max(0).min(3)
  }
  nature.tier *
  4 *
  (if stars == 1 { 10 } else if stars == 2 { 21 } else { 40 }) /
  10 +
  shared * 3
}

///|
fn prepare_well(run : @sim.Run) -> Unit {
  let mut rolls = 0
  while rolls < 12 {
    // Buy what makes a pair or suits the party, dearest first.
    for _ in 0..<run.shop.length() {
      let mut best = -1
      let mut most = 0
      for slot, kind in run.shop {
        if kind >= 0 && run.can_buy(slot) {
          let copies = run.copies(kind, 1) + run.copies(kind, 2) * 3
          let room = run.fielded().length() < run.limit()
          let score = if copies > 0 {
            20 + copies * 4 + @sim.roster[kind].tier
          } else if room {
            10 + value(run, kind, 1)
          } else {
            let worst = run
              .fielded()
              .iter()
              .fold(init=1000, (low, hero) => {
                low.min(value(run, hero.kind, hero.stars))
              })
            if value(run, kind, 1) > worst + 2 &&
              run.party.length() < run.limit() + 4 {
              value(run, kind, 1)
            } else {
              0
            }
          }
          if score > most {
            most = score
            best = slot
          }
        }
      }
      if best < 0 || !run.buy(best) {
        break
      }
    }
    // Make room on the bench.
    while run.party.length() - run.fielded().length() > 5 {
      let waiting = run.party.filter(hero => hero.cell < 0)
      waiting.sort_by((a, b) => {
        value(run, a.kind, a.stars) +
        run.copies(a.kind, a.stars) * 6 -
        value(run, b.kind, b.stars) -
        run.copies(b.kind, b.stars) * 6
      })
      run.sell(waiting[0].id) |> ignore
    }
    let floor_gold = if run.fate <= 8 || run.floor == 2 { 0 } else { 20 }
    if run.gold >= floor_gold + 4 &&
      run.next_rank() is Some(_) &&
      rolls % 2 == 0 {
      run.learn() |> ignore
    } else if run.gold >= floor_gold + 2 {
      run.reroll() |> ignore
    } else {
      break
    }
    rolls += 1
  }
  // The best stand on the board, each where it fights well.
  let order = run.party.copy()
  order.sort_by((a, b) => {
    value(run, b.kind, b.stars) - value(run, a.kind, a.stars)
  })
  let chosen : Array[Int32] = []
  let kinds : Array[Int32] = []
  for hero in order {
    if chosen.length() < run.limit() && !kinds.contains(hero.kind) {
      chosen.push(hero.id)
      kinds.push(hero.kind)
    }
  }
  for id in chosen {
    if run.hero(id) is Some(hero) && hero.cell < 0 {
      let out = run
        .fielded()
        .iter()
        .find_first(other => !chosen.contains(other.id))
      match out {
        Some(other) => run.station(id, other.cell) |> ignore
        None => ()
      }
    }
  }
  run.muster()
  let near = [19, 11, 27, 3, 35, 18, 10, 26, 2, 34]
  let far = [16, 8, 24, 0, 32, 17, 9, 25, 1, 33]
  let mut front = 0
  let mut back = 0
  for hero in run.fielded() {
    if @sim.roster[hero.kind].range >= 3 {
      run.station(hero.id, far[back]) |> ignore
      back += 1
    } else {
      run.station(hero.id, near[front]) |> ignore
      front += 1
    }
  }
  // Load the best heroes first.
  let strong = run.fielded()
  strong.sort_by((a, b) => {
    value(run, b.kind, b.stars) - value(run, a.kind, a.stars)
  })
  for hero in strong {
    while run.bag.length() > 0 && hero.items.length() < @sim.attunement {
      if !run.equip(hero.id, 0) {
        break
      }
    }
  }
}
