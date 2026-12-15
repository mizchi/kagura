///|
fn blade_tip(stance : Stroke) -> Vec3 {
  let body = stance.torso(world(v(0, 0, 0), 0))
  point(stance.sword(body, 0, 1), v(0, 0, -1.662))
}

///|
test "the tip clears the floor even at the low point of each slash" {
  let attacks : Array[@sim.Move] = [Heavy, Cut(1), Cut(2), Cut(3), Flare]
  for n, m in attacks {
    for i in 0..<@sim.timing(m).frames.end {
      let tip = blade_tip(stroke(m, i.to_double(), false))
      assert_true(tip.y > 0.015, msg="attack \{n} tick \{i} tip y \{tip.y}")
    }
  }
}

///|
test "buffering a combo carries the sword straight into the next windup" {
  let g = @sim.new_duel()
  for i in 0..<46 {
    let old = g.hero.motion
    let previous = blade_tip(
      sample_stroke(g.hero, g.hero.tick.to_double(), false),
    )
    let action : @sim.Action? = if i == 0 || i == 18 || i == 40 {
      Some(Attack)
    } else {
      None
    }
    g.step({ ..@sim.idle(), action, }, fn(_) {  })
    if old is Cut(_) && g.hero.motion != old {
      let gap = previous.distance(blade_tip(sample_stroke(g.hero, 0, false)))
      assert_true(gap < 0.38, msg="tip jumped \{gap} m")
    }
  }
  assert_true(g.hero.motion == Cut(3))
}
