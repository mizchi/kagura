///|
/// A workshop with the lighthouse built up to `floor` and dust to spend.
fn built(floor : Int32, dust : Double) -> World {
  let world = World::new(1)
  world.floor = floor
  world.dust = dust
  world.gathered = dust
  world
}

///|
/// Put these stars in an otherwise empty sky.
fn World::only_stars(self : World, kind : StarKind, count : Int32) -> Unit {
  self.stars.clear()
  for i in 0..<count {
    self.stars.push({
      kind,
      x: 200.0 + i.to_double() * 4.0,
      y: 100.0,
      vx: 0.0,
      vy: 0.0,
    })
  }
}

///|
test "the preview is what the throw pays" {
  let world = World::new(3)
  world.only_stars(White, 4)
  let found = world.preview(205.0, 100.0)
  assert_eq(found.count, 4)
  // Four stars at 1.6 times their worth.
  assert_true((found.gain - 6.4).abs() < 1.0e-9)
  assert_true(world.throw_net(205.0, 100.0))
  assert_eq(world.dust, found.gain)
  assert_eq(world.stars.length(), 0)
}

///|
test "big catches build the chain, small ones hold it, an empty throw ends it" {
  let world = World::new(1)
  for i in 0..<(chain_limit + 2) {
    world.winding = 0
    world.only_stars(White, chain_catch)
    assert_true(world.throw_net(204.0, 100.0))
    assert_eq(world.chain, (i + 1).min(chain_limit))
  }
  world.winding = 0
  world.only_stars(White, 1)
  assert_true(world.throw_net(204.0, 100.0))
  assert_eq(world.chain, chain_limit)
  world.winding = 0
  assert_true(world.throw_net(20.0, 300.0))
  assert_eq(world.chain, 0)
  assert_eq(world.misses, 1)
}

///|
test "the net has to be wound back in" {
  let world = World::new(1)
  assert_true(world.throw_net(10.0, 10.0))
  assert_true(!world.throw_net(10.0, 10.0))
  for _ in 0..<world.net_ticks() {
    world.step()
  }
  assert_true(world.throw_net(10.0, 10.0))
}

///|
test "machines earn what their card says" {
  let world = built(2, 1.0e6)
  for good in ([Helper, Balloon, Skiff] : Array[Good]) {
    for _ in 0..<7 {
      let before = world.machine_rate()
      let gain = world.gain(good)
      assert_true(world.buy(good))
      assert_true((world.machine_rate() - before - gain).abs() < 1.0e-6)
    }
  }
  let rate = world.machine_rate()
  let start = world.gathered
  // 840 seconds is a whole number of trips for all three.
  for _ in 0..<(840 * 60) {
    world.step()
  }
  let earned = (world.gathered - start) / 840.0
  assert_true((earned / rate - 1.0).abs() < 0.02)
}

///|
test "the fifth machine of a kind doubles all of them" {
  let world = built(1, 1.0e6)
  for _ in 0..<4 {
    assert_true(world.buy(Helper))
  }
  let four = world.machine_rate()
  assert_true(world.buy(Helper))
  assert_true((world.machine_rate() - four / 4.0 * 5.0 * 2.0).abs() < 1.0e-9)
}

///|
test "the two styles change different things" {
  let hands = built(2, 1000.0)
  let gears = built(2, 1000.0)
  for world in [hands, gears] {
    assert_true(world.buy(Helper))
    assert_true(world.must_choose_style())
  }
  let (star, rate) = (hands.star_value(), hands.machine_rate())
  hands.choose_style(Hands)
  gears.choose_style(Gears)
  assert_eq(hands.star_value(), star * hands_bonus)
  assert_eq(hands.machine_rate(), rate)
  assert_true(hands.net_ticks() < gears.net_ticks())
  assert_eq(gears.star_value(), star)
  assert_true((gears.machine_rate() - rate * gears_bonus).abs() < 1.0e-9)
  for world in [hands, gears] {
    world.only_stars(White, chain_catch)
    assert_true(world.throw_net(204.0, 100.0))
  }
  assert_eq(hands.rush, 0)
  assert_eq(gears.rush, rush_ticks)
  // The choice stands for the rest of the night.
  hands.choose_style(Gears)
  assert_eq(hands.style, Some(Hands))
}

///|
test "the lens brings meteors, or a better harbor" {
  let meteors = built(5, 100.0)
  meteors.night = 2
  meteors.choose_lens(Meteors)
  for _ in 0..<(meteor_gap * 60 * 5) {
    meteors.step()
  }
  let came = meteors.events.iter().filter(event => event is MeteorCame).count()
  assert_eq(came, 5)
  let harbor = built(5, 100.0)
  harbor.night = 2
  let (chance, ticks) = (harbor.chance(Moon), harbor.voyage_ticks(Moon))
  harbor.choose_lens(Harbor)
  assert_eq(harbor.chance(Moon), chance + harbor_bonus)
  assert_eq(harbor.voyage_ticks(Moon) * 2, ticks)
}

///|
test "a meteor does not raise the pace that sets its own worth" {
  let world = built(5, 100.0)
  world.hand_rate = 50.0
  world.only_stars(Meteor, 1)
  let worth = world.meteor_value()
  assert_true(world.throw_net(200.0, 100.0))
  assert_eq(world.dust, 100.0 + worth)
  assert_eq(world.hand_rate, 50.0)
}

///|
test "a failed voyage leaves a chart and dust, even with no income" {
  let mut failures = 0
  for seed in 1..<30 {
    let world = World::new(seed)
    world.floor = 3
    let before = world.chance(Comet)
    assert_true(world.sail(Comet))
    assert_true(!world.sail(Cloud))
    for _ in 0..<world.voyage_ticks(Comet) {
      world.step()
    }
    assert_true(world.voyage is None)
    if world.stones == 0 {
      failures += 1
      assert_eq(world.charts, 1)
      assert_eq(world.chance(Comet), before + chart_bonus)
      assert_true(world.dust > 0.0)
    } else {
      assert_eq(world.stones, 3)
      assert_eq(world.charts, 0)
    }
  }
  assert_true(failures > 10 && failures < 29)
}

///|
test "charts never make a voyage certain" {
  let world = built(3, 0.0)
  world.charts = 50
  for port in ports {
    assert_eq(world.chance(port), best_chance)
  }
}

///|
test "the lens waits for a dawn, and says so" {
  let world = built(4, 1.0e9)
  assert_true(world.needs_dawn())
  assert_true(world.floor_problem().contains("夜明け"))
  assert_true(!world.build_floor())
  assert_true(world.dawn())
  world.dust = 1.0e9
  assert_true(world.build_floor())
}

///|
test "a dawn keeps the lighthouse and what was learned, and takes the rest" {
  let world = built(4, 1.0e6)
  assert_true(world.buy(Helper))
  world.stones = 2
  world.charts = 3
  world.choose_style(Gears)
  assert_true(world.sail(Moon))
  let gained = world.new_seeds()
  let before = world.blessing()
  assert_true(world.dawn())
  assert_eq(
    (world.floor, world.seeds, world.stones, world.charts, world.night),
    (4, gained, 2, 3, 2),
  )
  assert_true(world.voyage is Some(_))
  assert_true(world.blessing() > before)
  assert_eq(world.dust, 0.0)
  assert_eq(world.machine_rate(), 0.0)
  assert_eq(world.style, None)
  assert_true(world.must_choose_style())
  assert_true(world.trips.iter().all(trips => trips.is_empty()))
}

///|
test "short nights add no seeds" {
  let world = built(4, 1.0e6)
  assert_true(world.dawn())
  let seeds = world.seeds
  world.gather(9.0e5)
  assert_eq(world.new_seeds(), 0)
  assert_true(!world.dawn())
  // Two nights to the same total are worth one.
  world.gather(seeds_need(seeds + 1) - 9.0e5)
  assert_eq(world.new_seeds(), 1)
}

///|
test "seeds_need is the least dust that earns the seeds" {
  for seeds in 1..<200 {
    assert_eq(seeds_for(seeds_need(seeds)), seeds)
    assert_true(seeds_for(seeds_need(seeds) - 3.0) < seeds)
  }
}

///|
test "goods come one at a time" {
  let world = World::new(1)
  fn open() {
    goods.iter().filter(good => world.unlocked(good)).count()
  }

  assert_eq(open(), 1)
  world.dust = 1.0e5
  for good in ([Helper, Cloth] : Array[Good]) {
    let before = open()
    assert_true(world.buy(good))
    assert_eq(open(), before + 1)
  }
  assert_true(!world.buy(Balloon))
  assert_true(world.build_floor())
  assert_true(world.buy(Balloon))
}

///|
test "nothing counts once the lamp is lit" {
  let world = built(6, 6.0e8)
  world.night = 2
  world.night_ticks = 10
  assert_true(world.buy(Helper))
  assert_true(world.build_floor())
  assert_true(world.done())
  let ticks = world.ticks
  world.step()
  assert_eq(world.ticks, ticks)
  assert_true(!world.buy(Helper))
  assert_true(!world.throw_net(10.0, 10.0))
  assert_true(!world.can_dawn())
}
