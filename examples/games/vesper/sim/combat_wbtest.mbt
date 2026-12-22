///|
fn advance(g : Duel, n : Int32, input~ : Input = idle()) -> Unit {
  for _ in 0..<n {
    g.step(input, fn(_) {  })
  }
}

///|
fn close_duel() -> Duel {
  let g = new_duel()
  g.hero.pos = v(0, 0, 2.4)
  g.warden.pos = v(0, 0, 0)
  g.locked = true
  g
}

///|
test "approach wakes the warden, who can kill a stationary player" {
  let g = new_duel()
  advance(g, 120)
  assert_false(g.awake)
  advance(g, 60, input={ ..idle(), forward: 1, })
  assert_true(g.awake)
  advance(g, 700)
  assert_eq(g.hero.hp, 0)
  assert_true(g.finished())
}

///|
test "damage occurs once at contact, a whiff does not freeze either fighter" {
  let g = close_duel()
  advance(g, 1, input={ ..idle(), action: Some(Attack), })
  advance(g, 10)
  assert_eq(g.warden.hp, BossHp)
  advance(g, 1)
  assert_eq(g.warden.hp, BossHp - 27)
  assert_eq(g.freeze.remaining, 3)
  advance(g, 20)
  assert_eq(g.warden.hp, BossHp - 27)
  let far = new_duel()
  advance(far, 1, input={ ..idle(), action: Some(PowerAttack), })
  advance(far, 31)
  assert_eq(far.warden.hp, BossHp)
  assert_eq(far.freeze.remaining, 0)
}

///|
test "heavy swing peaks at contact, then sparks and camera run during hitstop" {
  let g = close_duel()
  let heard : Array[String] = []
  let listen = fn(s : String) { heard.push(s) }
  g.step({ ..idle(), action: Some(PowerAttack), }, listen)
  for _ in 0..<(timing(Heavy).frames.contact - 7) {
    g.step(idle(), listen)
  }
  assert_false(heard.contains("heave"))
  g.step(idle(), listen)
  assert_true(heard.contains("heave"))
  for _ in 0..<5 {
    g.step(idle(), listen)
  }
  assert_false(heard.contains("heavy"))
  g.step(idle(), listen)
  assert_true(heard.contains("heavy"))
  assert_eq(g.freeze.remaining, 8)
  let at = g.hero.tick
  let view = g.camera(1.6)
  let hp = g.warden.hp
  advance(g, 3)
  assert_eq(g.hero.tick, at)
  assert_eq(g.warden.hp, hp)
  assert_true(g.camera(1.6).position.distance(view.position) > 0.01)
  guard g.burst is Some(burst) else { fail("missing sparks") }
  assert_eq(burst.age, 3)
}

///|
test "no impact sound or hitstop on a missed heavy swing" {
  let g = new_duel()
  let heard : Array[String] = []
  for i in 0..<62 {
    g.step(
      { ..idle(), action: if i == 0 { Some(PowerAttack) } else { None }, },
      fn(s) { heard.push(s) },
    )
    assert_eq(g.freeze.remaining, 0)
  }
  assert_true(heard.contains("heave"))
  assert_false(heard.contains("heavy"))
  assert_true(g.burst is None)
}

///|
test "a short tap rolls on release, a long hold sprints without rolling" {
  let g = new_duel()
  let held = { ..idle(), forward: 1, evade: true, }
  advance(g, 3, input=held)
  advance(g, 1, input={ ..idle(), forward: 1, })
  assert_true(g.hero.motion == Roll)
  assert_eq(g.stamina, 79.0)
  let h = new_duel()
  advance(h, 30, input=held)
  advance(h, 1)
  assert_true(h.hero.motion == Ready)
  assert_true(h.hero.pos.z < 5.0)
}

///|
test "roll invulnerability starts on frame 2 and ends after 18" {
  for frame in [1, 2, 18, 19] {
    let g = close_duel()
    g.hero.motion = Roll
    g.hero.tick = frame - 1
    g.warden.motion = Sweep
    g.warden.tick = timing(Sweep).frames.contact - 1
    advance(g, 1)
    assert_eq(
      g.hero.hp,
      if frame == 2 || frame == 18 {
        Vitality
      } else {
        Vitality - 28
      },
    )
  }
}

///|
test "guard on the ninth tick restores focus, the tenth consumes stamina" {
  for n in [9, 10] {
    let g = close_duel()
    g.warden.motion = Sweep
    g.warden.tick = timing(Sweep).frames.contact - n
    advance(g, n, input={ ..idle(), block: true, })
    assert_eq(g.hero.hp, Vitality)
    assert_eq(g.focus, if n == 9 { 75 } else { 50 })
    assert_eq(g.stamina, if n == 9 { 100.0 } else { 72.0 })
  }
}

///|
test "empty stamina and out of focus prevent spending, a flask takes time" {
  let g = new_duel()
  g.stamina = 1
  advance(g, 1, input={ ..idle(), action: Some(PowerAttack), })
  assert_true(g.hero.motion == Ready)
  g.stamina = 100
  g.focus = 0
  advance(g, 1, input={ ..idle(), action: Some(Cast), })
  assert_true(g.hero.motion == Ready)
  g.hero.hp = 50
  advance(g, 1, input={ ..idle(), action: Some(Heal), })
  advance(g, 34)
  assert_eq(g.hero.hp, 50)
  advance(g, 1)
  assert_eq(g.hero.hp, 114)
  assert_eq(g.flasks, 2)
}

///|
test "motion is camera relative and the ring contains the player" {
  let g = new_duel()
  advance(g, 1, input={ ..idle(), yaw: @math.PI / 2, })
  advance(g, 240, input={ ..idle(), forward: 1, })
  assert_true(g.hero.pos.x > 10.0)
  assert_true(g.hero.pos.length() <= Radius + 0.0001)
}

///|
test "an early input chains into the second and third cuts with distinct costs" {
  let g = new_duel()
  let attack = { ..idle(), action: Some(Attack), }
  advance(g, 1, input=attack)
  for n in [2, 3] {
    advance(g, 16)
    advance(g, 1, input=attack)
    advance(g, 5)
    assert_true(g.hero.motion == Cut(n))
  }
  assert_eq(g.stamina, 43.0)
}

///|
test "healing can be interrupted before the charge is consumed" {
  let g = close_duel()
  g.hero.hp = 70
  g.warden.motion = Sweep
  g.warden.tick = timing(Sweep).frames.contact - 6
  advance(g, 1, input={ ..idle(), action: Some(Heal), })
  advance(g, 45)
  assert_eq(g.hero.hp, 42)
  assert_eq(g.flasks, 3)
}

///|
test "locking on keeps both bodies in frame at minimum separation" {
  let g = close_duel()
  advance(g, 32, input={ ..idle(), forward: 1, })
  let vp = g.camera(16.0 / 9).view_projection_matrix()
  let mut last = -1.0
  for f in [g.hero, g.warden] {
    let clip = vp.mul_vec4(@math3d.Vec4::from_vec3(f.pos.add(v(0, 1, 0)), 1))
    let ndc = clip.x / clip.w
    assert_true(clip.w > 0 && ndc > last + 0.08 && ndc < 1)
    assert_true((clip.y / clip.w).abs() < 1)
    last = ndc
  }
}

///|
test "a press on the first frozen tick survives until the combo window opens" {
  let g = close_duel()
  let attack = { ..idle(), action: Some(Attack), }
  advance(g, 1, input=attack)
  advance(g, 11)
  assert_eq(g.freeze.remaining, 3)
  advance(g, 1, input=attack)
  advance(g, 2)
  assert_eq(g.hero.tick, 11)
  advance(g, 10)
  assert_true(g.hero.motion == Cut(1))
  advance(g, 1)
  assert_true(g.hero.motion == Cut(2))
}

///|
test "simultaneous contacts leave the final reaction in control of the hold" {
  let g = close_duel()
  g.hero.motion = Heavy
  g.hero.tick = timing(Heavy).frames.contact - 1
  g.warden.motion = Sweep
  g.warden.tick = timing(Sweep).frames.contact - 1
  advance(g, 1)
  assert_eq(g.warden.hp, BossHp - 69)
  assert_eq(g.hero.hp, Vitality - 28)
  assert_eq(g.freeze.remaining, 5)
}
