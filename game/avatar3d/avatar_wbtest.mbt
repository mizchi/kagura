///|
fn bone(name : String, parent : Int32, y : Double) -> @skeleton3d.Bone {
  {
    name,
    parent,
    local_transform: @transform3d.Transform3D::from_position(
      @math3d.Vec3::new(0.0, y, 0.0),
    ),
  }
}

///|
/// Two units tall: the lower half follows the hips, the upper half the spine.
fn box_avatar(
  clips : Map[Motion, @animation3d.AnimationClip],
  paces~ : Map[Motion, Double] = Map([]),
  extra~ : Array[@animation3d.AnimationClip] = [],
) -> Avatar raise AvatarError {
  // Two upright triangles, one per half.
  let bytes : Array[Byte] = []
  for
    value in [
      -1.0, -1.0, 0.0, 1.0, -1.0, 0.0, 1.0, -0.5, 0.0, -1.0, 0.5, 0.0, 1.0, 0.5,
      0.0, 1.0, 1.0, 0.0,
    ] {
    let bits = Float::from_double(value).reinterpret_as_int()
    for shift in [0, 8, 16, 24] {
      bytes.push(((bits >> shift) & 255).to_byte())
    }
  }
  let mesh = @gltf.mesh_from_gltf(
    (
      #|{"asset":{"version":"2.0"},"buffers":[{"byteLength":72}],
      #| "bufferViews":[{"buffer":0,"byteLength":72}],
      #| "accessors":[{"bufferView":0,"componentType":5126,"count":6,"type":"VEC3"}],
      #| "meshes":[{"primitives":[{"attributes":{"POSITION":0}}]}]}
    ),
    [Bytes::from_array(bytes)],
  ) catch {
    _ => raise AvatarError("test mesh")
  }
  let count = mesh.vertex_count()
  let skeleton = @skeleton3d.Skeleton::new(
    [bone("Hips", -1, 0.0), bone("Spine", 0, 0.0)],
    [@math3d.Mat4::identity(), @math3d.Mat4::identity()],
  )
  Avatar::new(
    skeleton,
    [
      {
        material: @scene3d.Material::new(),
        asset: @scene3d.SkinnedMeshAsset::new(mesh, {
          vertex_count: count,
          joint_indices: Array::makei(count * 4, i => {
            if i % 4 == 0 && mesh.vertex_data[i / 4 * 8 + 1] > 0.0 {
              1
            } else {
              0
            }
          }),
          weights: Array::makei(count * 4, i => {
            if i % 4 == 0 {
              1.0
            } else {
              0.0
            }
          }),
        }),
      },
    ],
    clips,
    height=4.0,
    paces~,
    repertoire=Repertoire::new(skeleton, extra, None),
  )
}

///|
/// Moves one bone to `values` at `times`.
fn clip(
  name : String,
  node_index : Int32,
  times : Array[Double],
  values : Array[Double],
) -> @animation3d.AnimationClip {
  {
    name,
    duration: times[times.length() - 1],
    channels: [
      { node_index, target: Translation, interpolation: Linear, times, values, },
    ],
  }
}

///|
fn run_for(
  avatar : Avatar,
  frames : Int32,
  velocity : @math3d.Vec3,
  grounded : Bool,
) -> Unit {
  for _ in 0..<frames {
    avatar.update(1.0 / 60.0, velocity~, grounded~)
  }
}

///|
test "the motion follows speed and support" {
  let avatar = box_avatar(Map([]))
  let still = @math3d.Vec3::zero()
  run_for(avatar, 10, still, true)
  assert_eq(avatar.motion(), Idle)
  run_for(avatar, 10, @math3d.Vec3::new(0.0, 0.0, 2.0), true)
  assert_eq(avatar.motion(), Walk)
  run_for(avatar, 10, @math3d.Vec3::new(0.0, 0.0, 9.0), true)
  assert_eq(avatar.motion(), Run)
  // A bump leaves the ground for a few frames only.
  run_for(avatar, 3, @math3d.Vec3::new(0.0, 0.0, 9.0), false)
  assert_eq(avatar.motion(), Run)
  run_for(avatar, 10, @math3d.Vec3::new(0.0, 0.0, 9.0), false)
  assert_eq(avatar.motion(), Jump)
  run_for(avatar, 1, still, true)
  assert_eq(avatar.motion(), Idle)
}

///|
test "the model stands on the given position at the requested height" {
  let avatar = box_avatar(Map([]))
  let feet = @math3d.Vec3::new(3.0, 1.0, -2.0)
  guard avatar.view(key="body", position=feet) is Element(_, _, node, _) else {
    fail("no mesh")
  }
  guard node.mesh is Some(mesh) else { fail("no mesh") }
  let bounds = mesh.bounds()
  let to_world = node.transform.to_mat4()
  let bottom = to_world.mul_vec4(@math3d.Vec4::new(0.0, bounds.min_y, 0.0, 1.0))
  let top = to_world.mul_vec4(@math3d.Vec4::new(0.0, bounds.max_y, 0.0, 1.0))
  assert_true(
    (bottom.x - 3.0).abs() < 1.0e-9 && (bottom.z + 2.0).abs() < 1.0e-9,
  )
  assert_true((bottom.y - 1.0).abs() < 1.0e-9)
  assert_true((top.y - 5.0).abs() < 1.0e-9)
}

///|
test "the character turns to where it moves, the short way round" {
  let avatar = box_avatar(Map([]))
  avatar.face(@math3d.Vec3::new(-0.1, 0.0, -1.0))
  run_for(avatar, 60, @math3d.Vec3::new(0.1, 0.0, -1.0).scale(5.0), true)
  // Both directions are close to -Z, on either side of ±π.
  assert_true(@math.cos(avatar.heading()) < -0.99)
  assert_true(@math.sin(avatar.heading()) > 0.05)
  // Standing still keeps the direction.
  let before = avatar.heading()
  run_for(avatar, 30, @math3d.Vec3::zero(), true)
  assert_eq(avatar.heading(), before)
}

///|
test "an action moves the upper body only, then ends" {
  let up = [0.0, 0.0, 0.0, 5.0, 0.0, 0.0, 5.0, 0.0, 0.0]
  let both : @animation3d.AnimationClip = {
    name: "shoot",
    duration: 1.0,
    channels: [
      ..clip("", 0, [0.0, 0.1, 1.0], up).channels,
      ..clip("", 1, [0.0, 0.1, 1.0], up).channels,
    ],
  }
  let avatar = box_avatar(Map([(Action, both)]))
  let max_x = () => {
    avatar.parts[0].asset.skinned_mesh(avatar.revision, []).bounds()
  }
  avatar.act(@math3d.Vec3::new(0.0, 0.0, 1.0))
  run_for(avatar, 30, @math3d.Vec3::zero(), true)
  assert_true(avatar.is_acting())
  // The lower half stays at -1..1 while the upper half moved by 5.
  assert_true((max_x().min_x + 1.0).abs() < 1.0e-6)
  assert_true((max_x().max_x - 6.0).abs() < 1.0e-6)
  run_for(avatar, 40, @math3d.Vec3::zero(), true)
  assert_false(avatar.is_acting())
  assert_true((max_x().max_x - 1.0).abs() < 1.0e-6)
}

///|
test "a recorded jump does not lift the body on top of the physics" {
  let jump = clip("jump", 0, [0.0, 0.5, 1.0], [
    0.0, 0.0, 0.0, 0.0, 3.0, 0.0, 0.0, 0.0, 0.0,
  ])
  let avatar = box_avatar(Map([(Jump, jump)]))
  assert_true((avatar.apex.unwrap() - 0.5).abs() < 0.03)
  run_for(avatar, 60, @math3d.Vec3::zero(), false)
  assert_eq(avatar.motion(), Jump)
  let bounds = avatar.parts[0].asset.skinned_mesh(avatar.revision, []).bounds()
  assert_true((bounds.max_y - 1.0).abs() < 1.0e-6)
  // It holds the top of the jump instead of landing in the air.
  assert_true(avatar.player.unwrap().current_time() <= avatar.apex.unwrap())
}

///|
test "a jump recorded on the spot keeps playing" {
  let jump = clip("jump", 1, [0.0, 1.0], [0.0, 0.0, 0.0, 1.0, 0.0, 0.0])
  let avatar = box_avatar(Map([(Jump, jump)]))
  assert_true(avatar.apex is None)
  run_for(avatar, 30, @math3d.Vec3::zero(), false)
  assert_eq(avatar.motion(), Jump)
  assert_true(avatar.player.unwrap().current_time() > 0.3)
}

///|
test "a recorded walk plays at normal speed at its own pace" {
  let walk = clip("walk", 1, [0.0, 10.0], [0.0, 0.0, 0.0, 1.0, 0.0, 0.0])
  // Four units tall, so 2 units per second are 0.5 heights per second.
  let velocity = @math3d.Vec3::new(0.0, 0.0, 2.0)
  let stock = box_avatar(Map([(Walk, walk)]))
  let recorded = box_avatar(Map([(Walk, walk)]), paces=Map([(Walk, 0.5)]))
  run_for(stock, 60, velocity, true)
  run_for(recorded, 60, velocity, true)
  assert_true((recorded.player.unwrap().current_time() - 1.0).abs() < 1.0e-6)
  assert_true(stock.player.unwrap().current_time() < 0.7)
}

///|
test "a played clip ends, stays or repeats as asked" {
  let wave = clip("wave", 1, [0.0, 0.5], [0.0, 0.0, 0.0, 1.0, 0.0, 0.0])
  let avatar = box_avatar(Map([]), extra=[wave])
  let still = @math3d.Vec3::zero()
  assert_false(avatar.play("missing"))
  assert_eq(avatar.playing(), None)
  assert_true(avatar.play("wave"))
  run_for(avatar, 20, still, true)
  assert_eq(avatar.playing(), Some("wave"))
  run_for(avatar, 20, still, true)
  assert_eq(avatar.playing(), None)
  let reach = () => {
    avatar.parts[0].asset.skinned_mesh(avatar.revision, []).bounds().max_x
  }
  ignore(avatar.play("wave", playback=Hold))
  run_for(avatar, 90, still, true)
  assert_eq(avatar.playing(), Some("wave"))
  assert_true((reach() - 2.0).abs() < 1.0e-6)
  ignore(avatar.play("wave", playback=Loop))
  run_for(avatar, 75, still, true)
  assert_eq(avatar.playing(), Some("wave"))
  assert_true(reach() < 1.9)
  avatar.stop()
  run_for(avatar, 20, still, true)
  assert_eq(avatar.playing(), None)
  assert_true((reach() - 1.0).abs() < 1.0e-6)
}

///|
test "a played clip does not hide what the character does next" {
  let wave = clip("wave", 1, [0.0, 0.5], [0.0, 0.0, 0.0, 1.0, 0.0, 0.0])
  let avatar = box_avatar(Map([]), extra=[wave])
  ignore(avatar.play("wave"))
  run_for(avatar, 40, @math3d.Vec3::new(0.0, 0.0, 9.0), true)
  assert_eq(avatar.playing(), None)
  assert_eq(avatar.motion(), Run)
}

///|
test "a variant has its own pose, size and colour" {
  let wave = clip("wave", 1, [0.0, 0.5], [0.0, 0.0, 0.0, 1.0, 0.0, 0.0])
  let first = box_avatar(Map([]), extra=[wave])
  let red = @math3d.Vec4::new(1.0, 0.0, 0.0, 1.0)
  let second = first.variant(height=2.0, color=red)
  assert_eq(second.height(), 2.0)
  assert_eq(second.scale, first.scale / 2.0)
  assert_eq(
    (second.parts[0].material.color.x, second.parts[0].material.color.y),
    (1.0, 0.0),
  )
  ignore(second.play("wave", playback=Hold))
  run_for(second, 60, @math3d.Vec3::zero(), true)
  run_for(first, 60, @math3d.Vec3::zero(), true)
  let reach = (avatar : Avatar) => {
    avatar.parts[0].asset.skinned_mesh(avatar.revision, []).bounds().max_x
  }
  assert_true((reach(first) - 1.0).abs() < 1.0e-6)
  assert_true((reach(second) - 2.0).abs() < 1.0e-6)
}
