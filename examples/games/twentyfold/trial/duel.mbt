///|
/// Heroes of similar worth on each side, everyone where it fights well.
fn random_posts(rng : @random.Rng, count : Int32) -> Array[@sim.Post] {
  let kinds : Array[Int32] = []
  while kinds.length() < count {
    let kind = rng.below(@sim.hero_count)
    if !kinds.contains(kind) {
      kinds.push(kind)
    }
  }
  posts_for(kinds)
}

///|
fn posts_for(kinds : Array[Int32]) -> Array[@sim.Post] {
  let near = [19, 11, 27, 3, 35, 18, 10, 26]
  let far = [16, 8, 24, 0, 32, 17, 9, 25]
  let mut front = 0
  let mut back = 0
  kinds.map(kind => {
    let cell = if @sim.roster[kind].range >= 3 {
      back += 1
      far[back - 1]
    } else {
      front += 1
      near[front - 1]
    }
    let post : @sim.Post = { kind, stars: 1, cell, items: [], }
    post
  })
}

///|
fn force(posts : Array[@sim.Post], relics~ : Array[Int32] = []) -> @sim.Force {
  { posts, relics, health: 0, damage: 0, }
}

///|
/// Percent of battles won by whoever has each hero, item, relic and trait.
/// 50 means it changes nothing; heroes should rise with their price.
fn duels() -> Unit {
  let rng = @random.Rng::new(5)
  let heroes = Array::makei(@sim.hero_count, _ => [0, 0])
  let traits = Array::makei(30, _ => [0, 0])
  let ways = Array::makei(3, _ => 0)
  for round in 0..<9000 {
    let ours = random_posts(rng, 6)
    let theirs = random_posts(rng, 6)
    let battle = @sim.Battle::new(
      force(ours),
      force(theirs).mirrored(),
      seed=round,
    )
    let won = battle.finish() == Won
    ways[0] += won.to_int()
    ways[1] += battle.tick
    ways[2] += battle.timed_out.to_int()
    for side, posts in [ours, theirs] {
      let good = won == (side == 0)
      for post in posts {
        heroes[post.kind][0] += 1
        heroes[post.kind][1] += good.to_int()
      }
      let counts = @sim.count_traits(posts.map(post => post.kind))
      for item in @sim.traits {
        let level = item.level(counts[item.index()])
        if level > 0 {
          let slot = item.index() * 2 + level - 1
          traits[slot][0] += 1
          traits[slot][1] += good.to_int()
        }
      }
    }
  }
  println(
    "first side won \{ways[0] * 100 / 9000}%, \{ways[1] / 9000 / 60}s, \{ways[2]} timeouts",
  )
  for tier in 1..<=5 {
    let line : Array[String] = []
    for kind in 0..<@sim.hero_count {
      if @sim.roster[kind].tier == tier {
        line.push(
          "\{@sim.roster[kind].name} \{heroes[kind][1] * 100 / heroes[kind][0].max(1)}",
        )
      }
    }
    println("\{tier}: \{line.join("  ")}")
  }
  println(
    @sim.traits
    .map(item => {
      let rate = (level : Int32) => {
        let pair = traits[item.index() * 2 + level]
        if pair[0] < 20 {
          "-"
        } else {
          "\{pair[1] * 100 / pair[0]}"
        }
      }
      "\{item.name()} \{rate(0)}/\{rate(1)}"
    })
    .join("  "),
  )
  let worth = (count : Int32, alter : (Array[@sim.Post], Int32) -> @sim.Force) => {
    let line : Array[String] = []
    for index in 0..<count {
      let mut won = 0
      for round in 0..<300 {
        let rng = @random.Rng::new(round * 13 + 7)
        let ours = random_posts(rng, 6)
        let theirs = random_posts(rng, 6)
        let one = @sim.Battle::new(
          alter(ours, index),
          force(theirs).mirrored(),
          seed=round,
        )
        won += (one.finish() == Won).to_int()
        let two = @sim.Battle::new(
          alter(theirs, index),
          force(ours).mirrored(),
          seed=round,
        )
        won += (two.finish() == Won).to_int()
      }
      line.push("\{index}:\{won * 100 / 600}")
    }
    line.join(" ")
  }
  println(
    "items " +
    worth(@sim.items.length(), (posts, item) => {
      force(
        posts.mapi((index, post) => {
          if index < 2 {
            { ..post, items: [item], }
          } else {
            post
          }
        }),
      )
    }),
  )
  println(
    "relics " +
    worth(@sim.relics.length(), (posts, relic) => force(posts, relics=[relic])),
  )
}
