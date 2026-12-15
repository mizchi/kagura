///|
fn shield_points(s : ShieldMotion) -> (Vec3, Vec3) {
  let root = world(v(0, 0, 0), 0)
  let body = s.stance(stroke(Ready, 0, false)).torso(root)
  let hand = s.grip(root, point(body, v(-0.48, 0.919, -0.28)))
  let shield = s.model(hand, 0)
  (point(shield, v(0, 0, 0)), point(shield, v(0.43, 0, 0)))
}

///|
test "the shield sweeps out and up, then settles back at the hip" {
  let g = @sim.new_duel()
  let mut s = lowered()
  let (rest, _) = shield_points(s)
  let mut last = shield_points(s)
  for i in 0..<48 {
    let held = i < 24
    g.step({ ..@sim.idle(), block: held, }, fn(_) {  })
    s = s.advance(g)
    let (hand, rim) = shield_points(s)
    let (old, edge) = last
    assert_true(hand.y < 1.28, msg="guard rose to \{hand.y} m at tick \{i}")
    assert_true(
      hand.distance(old) < 0.23 && rim.distance(edge) < 0.29,
      msg="shield jumped at tick \{i}",
    )
    if i == 2 {
      assert_true(hand.x < rest.x - 0.09 && hand.y > rest.y + 0.1)
    }
    if i == 23 {
      assert_true(
        hand.y > 1.15 &&
        hand.y < 1.25 &&
        hand.z < -0.65 &&
        rim.x > hand.x + 0.36,
      )
    }
    if i == 24 {
      assert_true(g.hero.motion == Ready && hand.y > old.y - 0.08)
    }
    if i == 47 {
      assert_true(hand.distance(rest) < 0.01)
    }
    last = (hand, rim)
  }
}

///|
test "quick re-guard reverses in place and a counter can start immediately" {
  let g = @sim.new_duel()
  let mut s = lowered()
  for i in 0..<22 {
    let (prev, _) = shield_points(s)
    g.step(
      {
        ..@sim.idle(),
        block: i < 8 || i >= 13,
        action: if i == 16 {
          Some(Attack)
        } else {
          None
        },
      },
      fn(_) {  },
    )
    s = s.advance(g)
    let (hand, _) = shield_points(s)
    assert_true(hand.distance(prev) < 0.3, msg="grip jumped at tick \{i}")
    if i == 16 {
      assert_true(g.hero.motion == Cut(1))
    }
  }
  let (down, _) = shield_points(lowered())
  let (hand, _) = shield_points(s)
  assert_true(hand.distance(down) < 0.05)
}

///|
test "a parry catches the blow on the raised shield and yields during hitstop" {
  let g = @sim.new_duel()
  let mut s = lowered()
  for _ in 0..<200 {
    let held = g.warden.motion == Sweep &&
      g.warden.tick >= @sim.timing(Sweep).frames.contact - 7
    g.step(
      {
        ..@sim.idle(),
        forward: if g.warden.motion == Ready {
          1
        } else {
          0
        },
        block: held,
      },
      fn(_) {  },
    )
    s = s.advance(g)
    if g.freeze.remaining > 0 {
      break
    }
  }
  assert_eq(g.hero.hp, @sim.Vitality)
  assert_eq(g.focus, 75)
  let (raised, _) = shield_points(s)
  guard g.burst is Some(hit) else { fail("missing contact") }
  assert_true(
    (hit.origin.y - raised.y).abs() < 0.08,
    msg="sparks off shield center",
  )
  let tick = g.hero.tick
  for _ in 0..<3 {
    g.step({ ..@sim.idle(), block: true, }, fn(_) {  })
    s = s.advance(g)
  }
  assert_eq(g.hero.tick, tick)
  let (yielded, _) = shield_points(s)
  assert_true(yielded.z - raised.z > 0.09)
}
