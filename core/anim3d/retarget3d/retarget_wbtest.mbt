///|
let axis_z : @math3d.Vec3 = @math3d.Vec3::new(0.0, 0.0, 1.0)

///|
fn bone(
  name : String,
  parent : Int32,
  x : Double,
  y : Double,
  turn~ : @math3d.Quaternion = @math3d.Quaternion::identity(),
) -> @skeleton3d.Bone {
  {
    name,
    parent,
    local_transform: @transform3d.Transform3D::from_position_rotation(
      @math3d.Vec3::new(x, y, 0.0),
      turn,
    ),
  }
}

///|
fn skeleton(bones : Array[@skeleton3d.Bone]) -> @skeleton3d.Skeleton {
  @skeleton3d.Skeleton::new(bones, bones.map(_ => @math3d.Mat4::identity()))
}

///|
/// Arms straight out.
fn t_pose() -> @skeleton3d.Skeleton {
  skeleton([
    bone("Hips", -1, 0.0, 1.0),
    bone("LeftArm", 0, 0.2, 0.5),
    bone("LeftForeArm", 1, 0.3, 0.0),
    bone("LeftHand", 2, 0.3, 0.0),
    bone("LeftUpLeg", 0, 0.1, 0.0),
    bone("LeftLeg", 4, 0.0, -0.5),
    bone("LeftFoot", 5, 0.0, -0.5),
  ])
}

///|
/// Twice the size, arms down, listed children first, with a turned arm bone and
/// a bone the other one does not have.
fn arms_down() -> @skeleton3d.Skeleton {
  let quarter = @math3d.Quaternion::from_axis_angle(axis_z, @math.PI / 2.0)
  skeleton([
    bone("LeftHand", 1, -0.6, 0.0),
    bone("LeftForeArm", 2, -0.6, 0.0),
    bone("LeftArm", 3, 0.2, 0.0, turn=quarter),
    bone("Extra", 4, 0.2, 1.0),
    bone("Hips", -1, 0.0, 2.0),
    bone("LeftUpLeg", 4, 0.2, 0.0),
    bone("LeftLeg", 5, 0.0, -1.0),
    bone("LeftFoot", 6, 0.0, -1.0),
  ])
}

///|
fn posed(
  skeleton : @skeleton3d.Skeleton,
  clip : @animation3d.AnimationClip,
  time : Double,
) -> Map[String, @math3d.Vec3] {
  let player = @animation3d.AnimationPlayer::new(clip)
  player.set_looping(false)
  player.set_time(time)
  let pose = rest_pose(skeleton)
  @animation3d.apply_node_poses(pose, player.sample())
  let places : Map[String, @math3d.Vec3] = Map([])
  for i, matrix in skeleton.compute_world_transforms(pose) {
    places[skeleton.bones[i].name] = place(matrix)
  }
  places
}

///|
/// Bends the elbow up by a quarter turn and lowers the hips by 0.2.
fn bend() -> @animation3d.AnimationClip {
  let half = (0.5 : Double).sqrt()
  {
    name: "bend",
    duration: 1.0,
    channels: [
      {
        node_index: 2,
        target: Rotation,
        interpolation: Linear,
        times: [0.0, 1.0],
        values: [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, half, half],
      },
      {
        node_index: 0,
        target: Translation,
        interpolation: Linear,
        times: [0.0, 1.0],
        values: [0.0, 1.0, 0.0, 0.0, 0.8, 0.0],
      },
    ],
  }
}

///|
fn assert_near(
  places : Map[String, @math3d.Vec3],
  name : String,
  x : Double,
  y : Double,
) -> Unit raise {
  let at = places[name]
  if (at.x - x).abs() > 1.0e-6 || (at.y - y).abs() > 1.0e-6 {
    fail("\{name} is at \{at.x}, \{at.y}; expected \{x}, \{y}")
  }
}

///|
test "limbs point the same way on a rig that rests differently" {
  let target = arms_down()
  let clip = Retarget::new(t_pose(), target).clip(bend())
  assert_eq(clip.name, "bend")
  assert_eq(clip.duration, 1.0)
  // At the start the source stands with its arm out, so the target does too.
  let start = posed(target, clip, 0.0)
  assert_near(start, "LeftArm", 0.4, 3.0)
  assert_near(start, "LeftForeArm", 1.0, 3.0)
  assert_near(start, "LeftHand", 1.6, 3.0)
  // The hips go down twice as far on legs of twice the length.
  let end = posed(target, clip, 1.0)
  assert_near(end, "Hips", 0.0, 1.6)
  assert_near(end, "LeftForeArm", 1.0, 2.6)
  assert_near(end, "LeftHand", 1.0, 3.2)
}

///|
test "a clip stays the same on its own skeleton" {
  let own = t_pose()
  let clip = Retarget::new(own, own).clip(bend())
  for time in [0.0, 0.4, 1.0] {
    let expected = posed(own, bend(), time)
    let actual = posed(own, clip, time)
    for name, at in expected {
      // Quaternion interpolation between the denser keys differs slightly.
      assert_true(actual[name].sub(at).length() < 0.01)
    }
  }
}

///|
test "skeletons without common bones give a clip that moves nothing" {
  let other = skeleton([bone("Tail", -1, 0.0, 1.0)])
  let clip = Retarget::new(t_pose(), other).clip(bend())
  assert_true(clip.channels.is_empty())
}
