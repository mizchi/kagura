///|
/// Full bout through the public API. No position, damage or boss timer overrides.
test "read the tell, deflect and counter to defeat the bell keeper" {
  let g = @sim.new_duel()
  let mut tell = 0
  let mut deflected = 0
  let mut broken = 0
  for tick in 0..<1800 {
    let mut action = None
    let mut block = false
    let m = @sim.timing(g.warden.motion)
    if m.damage > 0 &&
      g.warden.tick >= m.frames.contact - 7 &&
      g.warden.tick < m.frames.contact {
      block = true
    } else if g.hero.motion == Ready &&
      (
        g.warden.motion == Stagger ||
        (m.damage > 0 && g.warden.tick >= m.frames.contact)
      ) {
      action = if g.focus >= 25 {
        Some(@sim.Cast)
      } else {
        Some(@sim.PowerAttack)
      }
    }
    g.step({ ..@sim.idle(), forward: 1, lock: tick == 0, action, block, }, fn(
      s,
    ) {
      match s {
        "parry" => deflected += 1
        "tell" => tell += 1
        "break" => broken += 1
        _ => ()
      }
    })
    if g.finished() {
      break
    }
  }
  assert_true(tell >= 2 && deflected >= 2 && broken > 0)
  assert_eq(g.warden.hp, 0)
  assert_eq(g.hero.hp, @sim.Vitality)
  assert_false(g.locked)
}
