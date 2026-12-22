///|
/// Timing is relative to the simulation contact tick. The planted foot leads the
/// pelvis, shoulder and wrist. Momentum carries the tip past contact into recovery.
priv struct Stroke {
  weight : Double
  step : Double
  drop : Double
  twist : Double
  tilt : Double
  cloak : Double
  wrist : Vec3
  yaw : Double
  pitch : Double
  roll : Double
}

///|
fn sample_stroke(f : @sim.Fighter, t : Double, boss : Bool) -> Stroke {
  guard t < 5 && f.follow_from is Some((previous, tick)) else {
    return stroke(f.motion, t, boss)
  }
  let prev = stroke(previous, tick.to_double(), boss)
  let next = stroke(f.motion, 5, boss)
  let k = ease(t / 5)
  fn mix(a : Double, b : Double) -> Double {
    a + (b - a) * k
  }
  {
    weight: mix(prev.weight, next.weight),
    step: mix(prev.step, next.step),
    drop: mix(prev.drop, next.drop),
    twist: mix(prev.twist, next.twist),
    tilt: mix(prev.tilt, next.tilt),
    cloak: mix(prev.cloak, next.cloak),
    wrist: prev.wrist.lerp(next.wrist, k),
    yaw: mix(prev.yaw, next.yaw),
    pitch: mix(prev.pitch, next.pitch),
    roll: mix(prev.roll, next.roll),
  }
}

///|
fn stroke(m : @sim.Move, t : Double, boss : Bool) -> Stroke {
  let spec = @sim.timing(m)
  let hit = spec.frames.contact.to_double()
  let dt = t - hit
  let heavy = m == Heavy || m == Crush
  let reverse = m == Cut(2)
  let finish = m == Cut(3)
  let thrust = m == Lunge
  let side = if reverse { -1.0 } else { 1.0 }
  let pull = if spec.damage == 0 {
    0.0
  } else {
    ease(t / ((hit - 4).max(4.0) * 0.88))
  }
  let return_at = if heavy { 10.0 } else if finish { 8.0 } else { 5.0 }
  let reset = ease(
    (dt - return_at) /
    (spec.frames.end.to_double() - hit - return_at - 1).max(1.0),
  )
  let load = pull * (1.0 - reset)
  let plant = ease((dt + 9) / 7) * load
  let turn = ease((dt + 6.5) / 10)
  let arm = ease((dt + 4.7) / 8)
  // Heavy swings have a much larger arc above the shoulder and brake low.
  let cut = if heavy { ease((dt + 5.1) / 8) } else { ease((dt + 4) / 8) }
  let drag = ease((dt + 0.5) / 7)
  let over = @math.sin(@math.PI * ease((dt - 0.5) / 10))
  let waist = if thrust {
    -0.47 + 1.19 * turn
  } else if heavy {
    -0.74 + 1.38 * turn
  } else {
    side * (-0.94 + 1.89 * turn + 0.18 * over)
  }
  let back = if heavy { 0.23 - 0.84 * arm } else { 0.05 - 0.34 * arm }
  let height = if heavy { 0.14 } else if finish { 0.115 } else { 0.072 }
  let drop = load * (0.042 + height * ease((dt + 4.5) / 6.5) + 0.045 * over)
  let yaw = if heavy {
    0.95 - 1.39 * cut - 0.23 * over
  } else if thrust {
    0.37 - 0.48 * arm
  } else {
    side * ((if finish { 2.44 } else { 2.12 }) * (1 - 2 * cut) - 0.31 * over)
  }
  let pitch = if heavy {
    2.03 - 2.34 * cut - 0.038 * over
  } else if thrust {
    0.06 - 0.2 * arm
  } else if reverse {
    -0.61 + 1.3 * cut
  } else if finish {
    1.08 - 1.52 * cut
  } else if m == Flare {
    0.08 - 0.15 * cut
  } else {
    0.56 - 0.93 * cut
  }
  let grip = if heavy {
    v(0.36 - 0.22 * arm, 2.08 - 0.89 * arm, 0.013 - 0.59 * arm)
  } else if thrust {
    v(0.47, 1.45, -0.01 - arm * 0.76)
  } else {
    v(
      0.33 + side * (0.24 - 0.55 * arm),
      1.24 + pitch * 0.245,
      -0.255 - 0.426 * @math.sin(@math.PI * arm),
    )
  }
  {
    weight: load,
    step: plant,
    drop,
    twist: waist * load,
    tilt: back * load,
    cloak: side * load * (turn - drag),
    wrist: v(0.48, 0.919, -0.28).lerp(grip, load),
    yaw: 1.16 * (1 - load) + yaw * load,
    pitch: (if boss { -0.37 } else { 0.71 }) * (1 - load) + pitch * load,
    roll: 0.4 + (if heavy { 1.06 } else { side * 0.42 }) * load,
  }
}

///|
/// The torso rotates about the hips. Keep the lower body planted.
fn Stroke::torso(
  self : Stroke,
  root : Mat4,
  twist~ : Double = 0,
  tilt~ : Double = 0,
) -> Mat4 {
  root
  .multiply(Mat4::translation(0, 0.97 - self.drop, 0))
  .multiply(Mat4::rotation_y(self.twist + twist))
  .multiply(Mat4::rotation_x(self.tilt + tilt))
  .multiply(Mat4::translation(0, -0.97, 0))
}

///|
fn Stroke::sword(
  self : Stroke,
  body : Mat4,
  yaw : Double,
  scale : Double,
) -> Mat4 {
  world(point(body, self.wrist), yaw + self.yaw, scale~)
  .multiply(Mat4::rotation_x(self.pitch))
  .multiply(Mat4::rotation_z(self.roll))
}

///|
/// Equal-length upper and lower arm, elbow on the outside of the swing plane.
fn arm_joint(shoulder : Vec3, hand : Vec3, pole : Vec3, scale : Double) -> Vec3 {
  let d = hand.sub(shoulder)
  let n = d.normalize()
  let bend = pole.sub(n.scale(pole.dot(n))).normalize()
  let h = (0.1444 * scale * scale - d.length_squared() * 0.25).max(0.0).sqrt()
  shoulder.lerp(hand, 0.5).add(bend.scale(h))
}
