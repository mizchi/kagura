///|
test "a 1 always misses, a critical always hits, and an edge keeps one die" {
  assert_false(judge(1, 0, 50, 10, 20).success)
  assert_true(judge(20, 0, -30, 40, 20).success)
  assert_true(judge(8, 0, 4, 12, 20).success)
  assert_false(judge(7, 0, 4, 12, 20).success)
  let rng = @random.Rng::new(5)
  for _ in 0..<200 {
    let better = roll_d20(rng, 0, 10, edge=Advantage)
    assert_true(better.die >= better.spare && better.spare > 0)
    let worse = roll_d20(rng, 0, 10, edge=Disadvantage)
    assert_true(worse.die <= worse.spare)
    assert_eq(roll_d20(rng, 0, 10).spare, 0)
  }
  assert_eq(Edge::of(true, true), Flat)
}

///|
test "dice stay between their least and most" {
  let rng = @random.Rng::new(9)
  let dice = d(2, 6, bonus=3)
  for _ in 0..<200 {
    let sum = dice.roll(rng)
    assert_true(sum >= 5 && sum <= 15)
  }
  assert_eq(dice.doubled_average(), 20)
  assert_eq(dice.text(), "2d6+3")
}

///|
test "steps between hexes agree with their neighbors" {
  for cell in 0..<cells {
    let near = neighbors(cell)
    assert_true(near.length() >= 2 && near.length() <= 6)
    for other in near {
      assert_eq((distance(cell, other), distance(other, cell)), (1, 1))
    }
  }
  assert_eq(distance(cell_at(0, 0), cell_at(7, 0)), 7)
  assert_eq(within(cell_at(3, 2), 1).length(), 7)
  // A shot along a row passes every cell of it.
  assert_eq(line(cell_at(0, 2), cell_at(1, 2), 3), [
    cell_at(1, 2),
    cell_at(2, 2),
    cell_at(3, 2),
  ])
}

///|
test "every trait can reach its last level" {
  for kind in traits {
    let members = heroes_of(kind)
    let steps = kind.steps()
    assert_eq(
      (kind.name(), members >= steps[steps.length() - 1]),
      (kind.name(), true),
    )
    assert_eq(kind.level(steps[0] - 1), 0)
    assert_eq(kind.level(steps[1]), 2)
    assert_true(kind.amount(2) > kind.amount(1))
  }
}

///|
fn heroes_of(kind : Trait) -> Int32 {
  roster
  .iter()
  .take(hero_count)
  .filter(one => one.traits.contains(kind))
  .count()
}

///|
test "the same hero twice counts once for a trait" {
  let counts = count_traits([0, 0, 1])
  assert_eq(counts[Fighter.index()], 2)
  assert_eq(counts[Human.index()], 1)
}

///|
test "every pair of runes makes an item of its own, both ways round" {
  let made : Array[Int32] = []
  for a in 0..<rune_count {
    for b in a..<rune_count {
      guard combine(a, b) is Some(item) else { fail("no item for \{a} \{b}") }
      assert_eq(combine(b, a), Some(item))
      assert_false(made.contains(item))
      made.push(item)
    }
  }
  assert_eq(made.length(), items.length() - rune_count)
  assert_eq(combine(rune_count, 0), None)
}

///|
/// Two sides that keep each other busy.
fn sample_battle(seed : Int32) -> Battle {
  let post = (kind : Int32, stars : Int32, column : Int32, row : Int32) => {
    kind,
    stars,
    cell: cell_at(column, row),
    items: [],
  }
  let ours : Force = {
    posts: [post(1, 2, 3, 2), post(2, 1, 0, 1), post(5, 1, 0, 3)],
    relics: [],
    health: 0,
    damage: 0,
  }
  let theirs : Force = {
    posts: [post(goblin, 1, 4, 1), post(ogre, 1, 4, 3), post(shaman, 1, 7, 2)],
    relics: [],
    health: 0,
    damage: 0,
  }
  Battle::new(ours, theirs, seed~)
}

///|
test "a battle depends on nothing but its forces and its seed" {
  let first = sample_battle(3)
  let second = sample_battle(3)
  assert_eq(first.finish(), second.finish())
  assert_eq(first.tick, second.tick)
  assert_eq(
    first.fighters.map(one => (one.hp, one.dealt, one.taken, one.cell)),
    second.fighters.map(one => (one.hp, one.dealt, one.taken, one.cell)),
  )
  let other = sample_battle(4)
  other.finish() |> ignore
  assert_true(
    other.fighters.map(one => one.dealt) != first.fighters.map(one => one.dealt),
  )
}

///|
test "nobody shares a cell, and a battle always ends" {
  for seed in 0..<12 {
    let battle = sample_battle(seed)
    while battle.outcome is None {
      battle.step()
      let taken : Array[Int32] = []
      for fighter in battle.fighters {
        if fighter.alive() {
          assert_false(taken.contains(fighter.cell))
          taken.push(fighter.cell)
          assert_true(fighter.hp <= fighter.max_hp)
        }
      }
    }
    assert_true(battle.tick <= time_limit)
    let left = battle.living(Ours).length()
    assert_eq(battle.outcome == Some(Won), left > 0 && !battle.timed_out)
  }
}

///|
test "a floor can always be walked to its end" {
  for seed in 0..<60 {
    let floor = seed % floors
    let nodes = chart(@random.Rng::new(seed), floor)
    let last = nodes.length() - 1
    assert_eq(nodes[last].place, Boss)
    for index, node in nodes {
      if index != last {
        assert_true(node.next.length() > 0)
        for to in node.next {
          assert_eq(nodes[to].row, node.row + 1)
        }
      }
      if node.row > 0 {
        assert_true(nodes.iter().any(from => from.next.contains(index)))
      }
    }
    // A rest before the boss, and a fight to begin with.
    assert_true(
      nodes
      .iter()
      .all(node => {
        match node.row {
          0 => node.place == Fight
          6 => node.place == Camp
          _ => true
        }
      }),
    )
  }
}

///|
test "foes stand on their own half, each on a cell of its own" {
  for seed in 0..<40 {
    for place in [Place::Fight, Elite, Boss] {
      let foes = encounter(
        @random.Rng::new(seed),
        seed % floors,
        seed % 7,
        place,
        seed % 5,
        "",
      )
      assert_true(foes.posts.length() > 0)
      let taken : Array[Int32] = []
      for post in foes.posts {
        assert_true(place_of(post.cell).0 >= half)
        assert_false(taken.contains(post.cell))
        taken.push(post.cell)
      }
    }
  }
}

///|
/// One fighter against another, both with room for whatever a test does.
fn duel(
  ours : Int32,
  theirs : Int32,
  relics~ : Array[Int32] = [],
  held~ : Array[Int32] = [],
  items~ : Array[Int32] = [],
) -> (Battle, Fighter, Fighter) {
  let force = (kind, cell, items, relics) => {
    posts: [{ kind, stars: 1, cell, items, }],
    relics,
    health: 0,
    damage: 0,
  }
  let battle = Battle::new(
    force(ours, cell_at(3, 2), held, relics),
    force(theirs, cell_at(4, 2), items, []),
    seed=5,
  )
  (battle, battle.fighters[0], battle.fighters[1])
}

///|
fn resisted(battle : Battle) -> Bool {
  battle.events.iter().any(event => event is Resisted(_))
}

///|
test "inspiration rolls two dice and keeps the better, once" {
  let (battle, hero, foe) = duel(1, goblin)
  let dice : Array[Int32] = []
  for _ in 0..<40 {
    battle.inspire(Ours)
    let roll = battle.attack_roll(hero, foe)
    assert_true(roll.spare > 0 && roll.die >= roll.spare)
    dice.push(roll.die)
    assert_eq(battle.attack_roll(hero, foe).spare, 0)
  }
  assert_true(dice.iter().any(die => die < 20))
}

///|
test "the blood cup drinks from spells, the blood axe only from attacks" {
  let drunk = (relics : Array[Int32], held : Array[Int32], spell : Bool) => {
    let (battle, hero, foe) = duel(1, ogre, relics~, held~)
    hero.hp = 1
    if spell {
      battle.harm(hero, foe, 40, Fire) |> ignore
    } else {
      battle.wound(hero, foe, 40, spell=false) |> ignore
    }
    hero.healed
  }
  assert_true(drunk([blood_cup], [], true) > 0)
  assert_eq(drunk([blood_cup], [], false), 4)
  assert_eq(drunk([], [blood_axe], true), 0)
  assert_eq(drunk([], [blood_axe], false), 12)
}

///|
test "healing shows what was really gained" {
  let (battle, hero, _) = duel(1, goblin)
  let shown = () => {
    battle.events
    .iter()
    .filter_map(event => {
      if event is Mended(_, gain) {
        Some(gain)
      } else {
        None
      }
    })
    .collect()
  }
  battle.mend(hero, 50)
  assert_eq(shown(), [])
  hero.hp -= 3
  battle.mend(hero, 50)
  assert_eq(shown(), [3])
  battle.tick = tiring_at
  hero.hp -= 3
  battle.mend(hero, 50)
  assert_eq(shown(), [3])
}

///|
test "bards help with saving throws" {
  let bards : Array[Post] = []
  for kind, nature in roster {
    if nature.traits.contains(Bard) {
      bards.push({
        kind,
        stars: 1,
        cell: cell_at(bards.length() % 4, bards.length()),
        items: [],
      })
    }
  }
  let force = (posts : Array[Post]) => {
    posts,
    relics: [],
    health: 0,
    damage: 0,
  }
  let foes = force([{ kind: goblin, stars: 1, cell: cell_at(6, 2), items: [], }])
  let bonus = (posts : Array[Post]) => {
    let battle = Battle::new(force(posts), foes, seed=1)
    let foe = battle.living(Theirs)[0]
    battle.saving_throw(battle.fighters[0], foe).bonus
  }
  assert_eq(bonus(bards) - bonus([bards[0]]), Trait::Bard.amount(2))
}

///|
test "what hinders is halved for a boss and kept off by the calm amulet" {
  guard roster.search_by(one => one.quirks.contains(Boss)) is Some(boss) else {
    fail("no boss")
  }
  for
    who in (
      [(goblin, [], 2), (boss, [], 1), (goblin, [calm_amulet], 0)] :
      Array[(Int32, Array[Int32], Int32)]) {
    let (kind, items, halves) = who
    let (battle, hero, foe) = duel(1, kind, items~, relics=[hourglass])
    assert_eq(foe.stunned, 60 * halves)
    let mut saves = 0
    for _ in 0..<60 {
      foe.blinded = 0
      foe.taunted = 0
      battle.events.clear()
      battle.apply(hero, foe, Blind(100), Fire) |> ignore
      let saved = resisted(battle)
      assert_eq(foe.blinded, if saved { 0 } else { 50 * halves })
      battle.events.clear()
      battle.apply(hero, foe, Taunt(100), Fire) |> ignore
      let saved = resisted(battle)
      assert_eq(foe.taunted, if saved { 0 } else { 50 * halves })
      saves += saved.to_int()
    }
    // With the amulet there is nothing to resist.
    assert_eq(saves > 0, halves > 0)
  }
}
