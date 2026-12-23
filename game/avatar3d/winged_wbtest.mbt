///|
fn wing_skeleton() -> @skeleton3d.Skeleton {
  let quarter = @math3d.Quaternion::from_axis_angle(
    @math3d.Vec3::new(1.0, 0.0, 0.0),
    @math.PI / 2.0,
  )
  let root = @transform3d.Transform3D::from_components(
    @math3d.Vec3::zero(),
    quarter,
    @math3d.Vec3::one(),
  )
  let wing = fn(x : Double) {
    @transform3d.Transform3D::from_position(@math3d.Vec3::new(x, 0.0, 0.0))
  }
  @skeleton3d.Skeleton::new(
    [
      { name: "Hips", parent: -1, local_transform: root, },
      { name: "LeftWing", parent: 0, local_transform: wing(1.0), },
      { name: "LeftWing1", parent: 1, local_transform: wing(1.0), },
      { name: "RightWing", parent: 0, local_transform: wing(-1.0), },
      { name: "RightWing1", parent: 3, local_transform: wing(-1.0), },
    ],
    Array::make(5, @math3d.Mat4::identity()),
  )
}

///|
test "both wings rise and fall together, whatever the bone axes are" {
  let skeleton = wing_skeleton()
  guard winged_motions(skeleton).get(Jump) is Some(clip) else {
    fail("no clip")
  }
  let player = @animation3d.AnimationPlayer::new(clip)
  fn tips(seconds : Double) {
    player.set_time(seconds)
    let poses = skeleton.bones.map(bone => bone.local_transform)
    @animation3d.apply_node_poses(poses, player.sample())
    let world = skeleton.compute_world_transforms(poses)
    let origin = @math3d.Vec4::new(0.0, 0.0, 0.0, 1.0)
    (world[2].mul_vec4(origin), world[4].mul_vec4(origin))
  }

  let (left_up, right_up) = tips(clip.duration * 0.25)
  let (left_down, right_down) = tips(clip.duration * 0.75)
  assert_true(left_up.y > left_down.y + 0.5)
  assert_true((left_up.y - right_up.y).abs() < 1.0e-6)
  assert_true((left_down.y - right_down.y).abs() < 1.0e-6)
  assert_true((left_up.x + right_up.x).abs() < 1.0e-6)
}

///|
test "a skeleton without wings gets no motions" {
  let skeleton = @skeleton3d.Skeleton::new([], [])
  assert_true(winged_motions(skeleton).is_empty())
}

///|
test "a walking dragon swings diagonal legs together" {
  let legs = ["LeftArm", "RightUpLeg", "RightArm", "LeftUpLeg"]
  let bones : Array[@skeleton3d.Bone] = ["LeftWing", "RightWing", ..legs].map(name => {
    bone(name, -1, 1.0)
  })
  let skeleton = @skeleton3d.Skeleton::new(
    bones,
    Array::make(bones.length(), @math3d.Mat4::identity()),
  )
  let clip = winged_motions(skeleton)[Walk]
  let player = @animation3d.AnimationPlayer::new(clip)
  player.set_time(clip.duration * 0.25)
  let poses = skeleton.bones.map(bone => bone.local_transform)
  @animation3d.apply_node_poses(poses, player.sample())
  let foot = (index : Int32) => {
    poses[index].rotation.rotate_vec3(@math3d.Vec3::new(0.0, -1.0, 0.0)).z
  }
  assert_true(foot(2) > 0.3 && (foot(2) - foot(3)).abs() < 1.0e-9)
  assert_true(foot(4) < -0.3 && (foot(4) - foot(5)).abs() < 1.0e-9)
}
