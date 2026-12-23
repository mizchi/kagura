///|
/// One bone's swing around a model-space axis:
/// `rest + amount * sin(2π * time / duration - lag)`, in degrees.
priv struct Swing {
  bone : String
  axis : @math3d.Vec3
  rest : Double
  amount : Double
  lag : Double
}

///|
fn swing(
  bone : String,
  axis : @math3d.Vec3,
  amount : Double,
  rest~ : Double = 0.0,
  lag~ : Double = 0.0,
) -> Swing {
  { bone, axis, rest, amount, lag, }
}

///|
let axis_x : @math3d.Vec3 = @math3d.Vec3::new(1.0, 0.0, 0.0)

///|
let axis_y : @math3d.Vec3 = @math3d.Vec3::new(0.0, 1.0, 0.0)

///|
let axis_z : @math3d.Vec3 = @math3d.Vec3::new(0.0, 0.0, 1.0)

///|
/// The model faces +Z, so wings turn around Z; outer bones follow later.
fn wing_swings(amount : Double, rest : Double) -> Array[Swing] {
  let swings = []
  for side in [("Left", 1.0), ("Right", -1.0)] {
    let (name, sign) = side
    swings.push(swing("\{name}Wing", axis_z, amount * sign, rest=rest * sign))
    swings.push(swing("\{name}Wing1", axis_z, amount * 0.64 * sign, lag=0.8))
    swings.push(swing("\{name}Wing2", axis_z, amount * 0.5 * sign, lag=1.6))
  }
  swings
}

///|
fn tail_swings(amount : Double) -> Array[Swing] {
  Array::makei(6, i => {
    swing("Tail\{i + 1}", axis_y, amount, lag=(i + 1).to_double() * 0.6)
  })
}

///|
fn head_swings(amount : Double) -> Array[Swing] {
  [
    swing("Neck", axis_x, amount, lag=0.6),
    swing("Neck1", axis_x, amount, lag=1.0),
    swing("Head", axis_x, -1.5 * amount, lag=1.0),
  ]
}

///|
/// A trot: diagonal legs move together, and a leg bends while it swings forward.
fn leg_swings(stride : Double, bend : Double) -> Array[Swing] {
  let half = @math.PI / 2.0
  let swings = []
  for
    leg in [
      ("LeftArm", "LeftForeArm", 0.0),
      ("RightUpLeg", "RightLeg", 0.0),
      ("RightArm", "RightForeArm", @math.PI),
      ("LeftUpLeg", "LeftLeg", @math.PI),
    ] {
    let (upper, lower, lag) = leg
    // A positive turn around X carries a hanging leg backwards.
    swings.push(swing(upper, axis_x, -stride, lag~))
    swings.push(
      swing(lower, axis_x, bend / 2.0, rest=bend / 2.0, lag=lag - half),
    )
  }
  swings
}

///|
fn join(parts : Array[Array[Swing]]) -> Array[Swing] {
  let all = []
  for part in parts {
    all.append(part)
  }
  all
}

///|
fn bone_index(skeleton : @skeleton3d.Skeleton, name : String) -> Int32? {
  for i, bone in skeleton.bones {
    if bone.name == name {
      return Some(i)
    }
  }
  None
}

///|
fn is_winged(skeleton : @skeleton3d.Skeleton) -> Bool {
  bone_index(skeleton, "LeftWing") is Some(_) &&
  bone_index(skeleton, "RightWing") is Some(_)
}

///|
/// Rest-pose rotation of every bone in model space.
fn rest_rotations(skeleton : @skeleton3d.Skeleton) -> Array[@math3d.Quaternion] {
  fn resolve(i : Int32) -> @math3d.Quaternion {
    let bone = skeleton.bones[i]
    if bone.parent < 0 {
      bone.local_transform.rotation
    } else {
      resolve(bone.parent).multiply(bone.local_transform.rotation)
    }
  }

  Array::makei(skeleton.bone_count(), resolve)
}

///|
fn swing_clip(
  name : String,
  duration : Double,
  skeleton : @skeleton3d.Skeleton,
  world : Array[@math3d.Quaternion],
  swings : Array[Swing],
) -> @animation3d.AnimationClip {
  let keys = 24
  let channels : Array[@animation3d.AnimChannel] = []
  for swing in swings {
    guard bone_index(skeleton, swing.bone) is Some(index) else { continue }
    let bone = skeleton.bones[index]
    let parent = if bone.parent < 0 {
      @math3d.Quaternion::identity()
    } else {
      world[bone.parent]
    }
    let times : Array[Double] = []
    let values : Array[Double] = []
    for key in 0..<=keys {
      let ratio = key.to_double() / keys.to_double()
      let degrees = swing.rest +
        swing.amount * @math.sin(2.0 * @math.PI * ratio - swing.lag)
      // Turn around a model-space axis, written in the parent's space.
      let turned = parent
        .inverse()
        .multiply(
          @math3d.Quaternion::from_axis_angle(
            swing.axis,
            degrees * @math.PI / 180.0,
          ),
        )
        .multiply(parent)
        .multiply(bone.local_transform.rotation)
        .normalize()
      times.push(duration * ratio)
      values.append([turned.x, turned.y, turned.z, turned.w])
    }
    channels.push({
      node_index: index,
      target: Rotation,
      interpolation: Linear,
      times,
      values,
    })
  }
  { name, channels, duration, }
}

///|
/// Motions for a winged quadruped. The auto-rigger has none, but it gives every
/// dragon the same bone names, so these work on all of them. Empty when the
/// skeleton has no wings.
pub fn winged_motions(
  skeleton : @skeleton3d.Skeleton,
) -> Map[Motion, @animation3d.AnimationClip] {
  if !is_winged(skeleton) {
    return Map([])
  }
  let world = rest_rotations(skeleton)
  let clip = (name, duration, parts) => {
    swing_clip(name, duration, skeleton, world, join(parts))
  }
  Map([
    (
      Idle,
      clip("idle", 3.2, [
        wing_swings(4.0, 0.0),
        tail_swings(4.0),
        head_swings(2.0),
      ]),
    ),
    (
      Walk,
      clip("walk", 1.1, [
        wing_swings(4.0, 4.0),
        tail_swings(5.0),
        head_swings(2.0),
        leg_swings(20.0, 28.0),
      ]),
    ),
    (
      Run,
      clip("run", 0.6, [
        wing_swings(8.0, -6.0),
        tail_swings(6.0),
        head_swings(4.0),
        leg_swings(32.0, 44.0),
      ]),
    ),
    (
      Jump,
      clip("fly", 0.8, [
        wing_swings(28.0, -18.0),
        tail_swings(7.0),
        head_swings(4.0),
        [
          swing("LeftUpLeg", axis_x, 3.0, rest=28.0),
          swing("RightUpLeg", axis_x, 3.0, rest=28.0),
          swing("LeftArm", axis_x, 3.0, rest=20.0),
          swing("RightArm", axis_x, 3.0, rest=20.0),
        ],
      ]),
    ),
    (
      // Rears back, then thrusts the open jaw forward.
      Action,
      clip("bite", 0.6, [
        [
          swing("Neck", axis_x, -14.0),
          swing("Neck1", axis_x, -14.0),
          swing("Head", axis_x, 14.0),
          swing("Jaw", axis_x, 14.0, rest=14.0, lag=1.6),
        ],
      ]),
    ),
  ])
}
