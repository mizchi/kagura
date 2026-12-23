///|
priv struct Rig {
  body : Batch
  cape : Batch
  blade : Batch
  shield : Batch
  joints : Batch
  cloth : Batch
  light : Batch
}

///|
fn rig(boss : Bool) -> Rig {
  {
    body: batch(armour(boss)),
    cape: batch(cape(boss)),
    blade: batch(blade()),
    shield: batch(aegis()),
    joints: batch(beam_mesh(Metal)),
    cloth: batch(beam_mesh(Cloth)),
    light: batch(beam_mesh(Light)),
  }
}

///|
fn ease(x : Double) -> Double {
  let t = x.clamp(min=0, max=1)
  t * t * (3 - 2 * t)
}

///|
fn Rig::pose(
  self : Rig,
  f : @sim.Fighter,
  boss : Bool,
  time : Double,
  fx : @fx3d.Batch,
  drawn : @scene3d.DrawnScene,
  shield~ : ShieldMotion = lowered(),
  hit? : @sim.Burst,
) -> Array[Batch] {
  let parts = [
    self.body,
    self.cape,
    self.blade,
    self.shield,
    self.joints,
    self.cloth,
    self.light,
  ]
  for b in parts {
    b.data.clear()
  }
  let scale = if boss { 1.71 } else { 1.0 }
  let t = f.tick.to_double()
  let spec = @sim.timing(f.motion)
  let contact = spec.frames.contact.to_double()
  let attacking = spec.damage > 0
  let down = f.motion == Fallen
  let swing = shield.stance(sample_stroke(f, t, boss))
  let stumble = if f.motion == Stagger {
    1.0 - ease(t / (if boss { 90.0 } else { 24.0 }))
  } else {
    0.0
  }
  let roll = if f.motion == Roll { ease(t / 31) } else { 0.0 }
  let curl = @math.sin(roll * @math.PI)
  let fall = if down { ease(t / 45) } else { 0.0 }
  let stride = @math.sin(f.stride) * f.speed
  let rise = f.lift() +
    scale *
    (
      0.036 * stride.abs() +
      0.014 * @math.sin(time * 2.7) -
      0.36 * curl -
      0.685 * fall
    )
  let pivot = v(0, 0.97, 0)
  let root = world(f.pos.add(v(0, rise, 0)), f.yaw, scale~)
    .multiply(tr(pivot))
    .multiply(Mat4::rotation_x(-2 * @math.PI * roll + fall * 1.54))
    .multiply(tr(pivot.negate()))
  // The shoulders give way in the direction of the cut before the feet move.
  // Use the same clock as the sparks so the recoil builds during hitstop.
  let (flinch, turn) = match hit {
    Some(b) if b.cause is Cut(_) || b.cause == Heavy || b.cause == Flare => {
      let age = b.age.to_double()
      let force = b.force.to_double()
      let jolt = ease((age + 1) / (force * 0.7 + 1)) *
        (1 - ease((age - force * 0.7) / (8 + force)))
      let side = if b.cause == Cut(2) {
        1.0
      } else if b.cause == Heavy {
        -0.28
      } else {
        -1.0
      }
      (jolt * (0.06 + force * 0.04), jolt * side * 0.31)
    }
    _ => (0.0, 0.0)
  }
  let body = swing.torso(
    root,
    twist=-stride * 0.13 + turn,
    tilt=-f.speed * 0.14 - curl * 0.91 - 0.76 * stumble + flinch,
  )
  let name = if boss { "warden" } else { "hero" }
  drawn.add(name, root, subject=name)
  self.body.put(body, power=if f.flash > 0 { 1.91 } else { 1.0 })
  drawn.add(name, body, part="body", mesh=self.body.mesh)
  let cape = body
    .multiply(tr(v(0, 1.55, 0)))
    .multiply(Mat4::rotation_y(-swing.cloak * 0.76))
    .multiply(
      Mat4::rotation_x(
        -0.32 * f.speed -
        curl * 0.32 -
        swing.cloak.abs() * 0.69 -
        swing.step * 0.23,
      ),
    )
    .multiply(tr(v(0, -1.55, 0)))
  self.cape.put(cape)
  drawn.add(name, cape, part="cape", mesh=self.cape.mesh)
  let steel = if boss { 0x826247 } else { Steel }
  let sip = if f.motion == Drink {
    ease(t / 22) * (1.0 - ease((t - 40) / 22))
  } else {
    0.0
  }
  let sword = swing.sword(body, f.yaw, scale)
  blade_trail(fx, f, boss, root, sword)
  for side in [-1.0, 1.0] {
    let step = side * stride
    let x = side * 0.185
    let brace = side *
      (0.126 * swing.weight + 0.18 * swing.step + 0.145 * shield.brace)
    let lift = if side < 0 {
      0.114 *
      @math.sin((swing.step + shield.brace).clamp(min=0, max=1) * @math.PI)
    } else {
      0.0
    }
    let hip = point(root, v(x * 0.81, 0.911 - swing.drop, 0))
    let knee = point(
      root,
      v(
        x * 1.09 + brace * 0.27,
        0.524 + curl * 0.29 + f.lift() * 0.11 - swing.drop * 0.48 + lift * 0.42,
        -0.112 - step * 0.216 - curl * 0.263 + brace * 0.47 - swing.drop * 0.91,
      ),
    )
    let sole = point(
      root,
      v(
        x * 1.22 + 0.34 * brace,
        0.104 + lift + 0.179 * step.max(0.0) + 0.49 * curl + f.lift() * 0.14,
        0.028 - step * 0.387 + side * 0.109 + brace,
      ),
    )
    self.cloth.link(hip, knee, scale * 0.134, Hide)
    self.joints.link(knee.lerp(hip, 0.18), knee, scale * 0.151, steel)
    self.joints.link(knee, sole, scale * 0.112, Iron)
    self.joints.link(
      knee.lerp(sole, 0.16),
      knee.lerp(sole, 0.76),
      scale * 0.118,
      steel,
    )
    self.joints.link(
      knee.lerp(sole, 0.19),
      knee.lerp(sole, 0.24),
      scale * 0.128,
      Gold,
    )
    self.cloth.link(
      sole,
      sole.add(@sim.facing(f.yaw).scale(0.227 * scale)),
      scale * 0.105,
      0x211a24,
    )
    let shoulder = point(body, v(side * 0.37, 1.421, 0))
    let hand = if side > 0 {
      point(sword, v(0, 0, 0))
    } else {
      let rest = point(
        body,
        v(
          -0.48 - 0.12 * swing.weight,
          0.919 + step * 0.077 + swing.weight * 0.24,
          -0.28 + step * 0.132 + swing.step * 0.29,
        ),
      )
      shield.grip(root, rest).lerp(point(body, v(-0.115, 1.72, -0.239)), sip)
    }
    let pole = point(body, v(side * 0.78, 1.21, 0.31)).sub(shoulder)
    let elbow = arm_joint(shoulder, hand, pole, scale)
    self.joints.link(elbow, elbow.lerp(shoulder, 0.32), 0.131 * scale, Iron)
    if side > 0 {
      self.cloth.link(shoulder, elbow, 0.109 * scale, Hide)
      self.joints.link(elbow, hand, 0.105 * scale, steel)
      self.joints.link(hand.lerp(elbow, 0.28), hand, 0.092 * scale, Gold)
      self.joints.link(
        hand.lerp(elbow, 0.21),
        hand.add(v(0, -0.072 * scale, 0)),
        0.094 * scale,
        Iron,
      )
      self.blade.put(
        sword,
        hex=if boss { 0xffb982 } else { 0xffffff },
        power=1 + swing.weight * 0.36,
      )
      drawn.add(name, sword, part="sword", mesh=self.blade.mesh)
      if boss || (attacking && (t - contact).abs() <= 5) {
        let c = if boss {
          if f.motion == Lunge {
            0xff3244
          } else if f.motion == Crush {
            0xffba38
          } else {
            0xff6821
          }
        } else if f.motion == Flare {
          0x6dffff
        } else {
          0xffec9e
        }
        self.light.link(
          point(sword, v(0, 0.036, -0.35)),
          point(sword, v(0, 0, -1.69)),
          scale * (0.009 + swing.weight * 0.009),
          c,
        )
        if boss && contact - t <= 12 && t < contact {
          for j in 0..<9 {
            let a = j.to_double() * 2.4 + time * 6
            self.light.link(
              hand,
              point(sword, v(@math.sin(a) * 0.21, @math.cos(a) * 0.21, -0.46)),
              0.024,
              0xffcc59,
            )
          }
        }
        if f.motion == Flare {
          self.light.link(
            point(sword, v(0, 0, -1.1)),
            point(sword, v(0, 0, -3.86)),
            0.033,
            c,
          )
        }
      }
    } else {
      self.cloth.link(shoulder, elbow, 0.11 * scale, Hide)
      self.joints.link(elbow, hand, 0.104 * scale, steel)
      self.joints.link(
        hand.lerp(elbow, 0.35),
        hand.lerp(elbow, 0.26),
        scale * 0.119,
        Gold,
      )
      self.joints.link(
        hand.lerp(elbow, 0.23),
        hand.add(v(0, -0.097 * scale, 0)),
        0.108 * scale,
        Iron,
      )
      if !boss && sip < 0.1 {
        let model = shield.model(hand, f.yaw)
        self.shield.put(model)
        drawn.add(name, model, part="shield", mesh=self.shield.mesh)
      }
      if sip > 0 {
        self.light.link(hand, hand.add(v(0, 0.22, 0)), 0.089, 0xffac33)
      }
    }
  }
  parts
}
