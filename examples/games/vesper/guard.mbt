///|
/// Guard presentation runs separately from the combat guard and parry timers.
priv struct ShieldMotion {
  arm : @spring.Spring
  brace : Double
  recoil : Double
}

///|
fn lowered() -> ShieldMotion {
  { arm: @spring.Spring::new(0), brace: 0, recoil: 0, }
}

///|
/// One step per 60 Hz simulation tick, including hitstop. Carry momentum across
/// a release or re-press. Attacking or rolling pulls the shield clear faster.
fn ShieldMotion::advance(self : ShieldMotion, g : @sim.Duel) -> ShieldMotion {
  let raising = g.hero.motion == Guarding
  let cancel = !raising && g.hero.motion != Ready
  let recoil = match g.burst {
    Some(b) if b.age < 12 &&
      (b.cause == Sweep || b.cause == Crush || b.cause == Lunge) => {
      let t = b.age.to_double()
      ease(t / 3) * (1 - ease((t - 3) / 9))
    }
    _ => 0.0
  }
  let (target, pull, drag) = if raising {
    (1.0, if g.freeze.remaining > 0 { 0.29 } else { 0.136 }, 0.59)
  } else if cancel {
    (0.0, 0.224, 0.46)
  } else {
    (0.0, 0.069, 0.59)
  }
  let arm = self.arm.step(
    target,
    stiffness=pull,
    retention=drag,
    min=0,
    max=1.085,
  )
  let lift = arm.value
  let brace = self.brace +
    (lift - self.brace) * (if cancel { 0.65 } else { 0.37 })
  if (target - lift).abs() < 0.002 &&
    (target - brace).abs() < 0.004 &&
    arm.velocity.abs() < 0.002 {
    return {
      arm: @spring.Spring::new(target),
      brace: target,
      recoil: recoil * target,
    }
  }
  { arm, brace, recoil: recoil * lift, }
}

///|
/// The left shoulder leads. The hips settle a little later, while the sword
/// arm draws back to leave space for the rim.
fn ShieldMotion::stance(self : ShieldMotion, base : Stroke) -> Stroke {
  let k = self.brace
  if k == 0 {
    return base
  }
  {
    ..base,
    drop: base.drop + 0.128 * k + 0.05 * self.recoil,
    tilt: base.tilt - 0.235 * k + 0.18 * self.recoil,
    twist: base.twist - 0.52 * k + 0.14 * self.recoil,
    cloak: base.cloak + 0.33 * k,
    wrist: base.wrist.add(v(0.02, 0.18, 0.08).scale(k)),
    yaw: base.yaw - 0.29 * k,
    pitch: base.pitch - 0.34 * k,
  }
}

///|
/// Clear the hip before turning the shield face toward the opponent.
fn ShieldMotion::grip(self : ShieldMotion, root : Mat4, rest : Vec3) -> Vec3 {
  let k = self.arm.value
  if k == 0 {
    return rest
  }
  let arc = (1.0 - k).max(0.0)
  let target = v(
    -0.32 - 0.88 * arc,
    @sim.ShieldHeight + 0.14 * arc - 0.06 * self.recoil,
    -0.76 + 0.145 * self.recoil,
  )
  rest.lerp(point(root, target), k)
}

///|
fn ShieldMotion::model(self : ShieldMotion, hand : Vec3, yaw : Double) -> Mat4 {
  let turn = ease((self.arm.value - 0.08) / 0.92)
  world(hand, yaw - 1.22 + 1.04 * turn - 0.16 * self.recoil)
  .multiply(
    Mat4::rotation_x(
      0.15 * self.arm.value - 0.72 * self.arm.velocity + 0.19 * self.recoil,
    ),
  )
  .multiply(Mat4::rotation_z(0.42 * self.arm.value))
}
