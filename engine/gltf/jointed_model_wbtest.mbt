///|
fn float_bytes(values : Array[Double]) -> Bytes {
  let bytes : Array[Byte] = []
  for value in values {
    bytes.append(f32_to_bytes(value))
  }
  Bytes::from_array(bytes)
}

///|
/// Buffer 0 is an upright triangle that faces +Z, with its normals. The nodes,
/// materials and further parts come from the test.
fn triangle_model(
  rest : String,
  more~ : Array[Double] = [],
) -> JointedModel raise GltfError {
  let triangle = [
    0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0,
    0.0, 1.0,
  ]
  let bytes = float_bytes([..triangle, ..more])
  let source =
    $|{"asset":{"version":"2.0"},"buffers":[{"byteLength":\{bytes.length()}}],
    $| "bufferViews":[{"buffer":0,"byteLength":36},
    $|  {"buffer":0,"byteOffset":36,"byteLength":36},
    $|  {"buffer":0,"byteOffset":72,"byteLength":\{bytes.length() - 72}}],
    $| "scenes":[{"nodes":[0]}],
    $| \{rest}}
  jointed_model_from_gltf(source, [bytes])
}

///|
let triangle_accessors : String =
  #|{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3"},
  #|{"bufferView":1,"componentType":5126,"count":3,"type":"VEC3"}

///|
/// The corners of a part once its bones are in the given places.
fn posed(
  model : JointedModel,
  part : Int32,
  pose : Array[@transform3d.Transform3D],
) -> Array[Double] {
  let skeleton = model.skeleton
  let mesh = @scene3d.SkinnedMeshAsset::new(
    model.parts[part].mesh,
    model.parts[part].skin,
  ).skinned_mesh(
    0,
    skeleton.compute_skinning_matrices(skeleton.compute_world_transforms(pose)),
  )
  let corners : Array[Double] = []
  for i in 0..<mesh.vertex_count() {
    corners.append(mesh.vertex_data[i * 8:i * 8 + 3].to_owned())
  }
  corners.map(value => (value * 1.0e6).round() / 1.0e6 + 0.0)
}

///|
fn rest_pose(model : JointedModel) -> Array[@transform3d.Transform3D] {
  model.skeleton.bones.map(bone => bone.local_transform)
}

///|
test "without a skin every node is a bone that carries its meshes" {
  let model = triangle_model(
    (
      $|"nodes":[{"name":"door","translation":[5,0,0],"children":[1,2]},
      $| {"name":"wing","mesh":0,"translation":[0,2,0],"scale":[2,1,1]},
      $| {"name":"knob","mesh":1,"rotation":[0,0.7071067811865476,0,0.7071067811865476]}],
      $|"meshes":[{"primitives":[{"attributes":{"POSITION":0,"NORMAL":1},"material":0}]},
      $| {"primitives":[{"attributes":{"POSITION":0,"NORMAL":1},"material":1},
      $|  {"attributes":{"POSITION":0,"NORMAL":1},"material":0}]}],
      $|"materials":[{"pbrMetallicRoughness":{"baseColorFactor":[1,0,0,1]}},
      $| {"pbrMetallicRoughness":{"baseColorFactor":[0,0,1,1]}}],
      $|"accessors":[\{triangle_accessors}]
    ),
  )
  assert_false(model.skinned)
  assert_eq(model.skeleton.bones.map(bone => bone.name), [
    "scene", "door", "wing", "knob",
  ])
  assert_eq(model.skeleton.bones.map(bone => bone.parent), [-1, 0, 1, 1])
  // One part for each material: red on the wing and the knob, blue on the knob.
  assert_eq(model.parts.map(part => part.color.x), [1.0, 0.0])
  assert_eq(model.parts.map(part => part.mesh.triangle_count()), [2, 1])
  let rest = rest_pose(model)
  assert_eq(posed(model, 1, rest), [
    5.0, 0.0, 0.0, 5.0, 0.0, -1.0, 5.0, 1.0, 0.0,
  ])
  // The door carries both when it moves.
  rest[1] = rest[1].with_position(@math3d.Vec3::zero())
  assert_eq(posed(model, 0, rest), [
    0.0, 2.0, 0.0, 2.0, 2.0, 0.0, 0.0, 3.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.0,
    1.0, 0.0,
  ])
}

///|
test "a mirrored or stretched node keeps the front of its surfaces outside" {
  let model = triangle_model(
    (
      $|"nodes":[{"mesh":0,"scale":[-1,1,1],
      $| "rotation":[0,0.3826834323650898,0,0.9238795325112867],"children":[1]},
      $| {"mesh":0,"scale":[1,1,4],"rotation":[0.3826834323650898,0,0,0.9238795325112867]}],
      $|"meshes":[{"primitives":[{"attributes":{"POSITION":0,"NORMAL":1}}]}],
      $|"accessors":[\{triangle_accessors}]
    ),
  )
  let mesh = model.parts[0].mesh
  assert_eq(mesh.triangle_count(), 2)
  assert_eq(mesh.flipped_triangles(), [])
  // The normals stay at a right angle to the surface, with length 1.
  for i in 0..<2 {
    let at = (vertex : Int32, first : Int32) => {
      let at = (i * 3 + vertex) * 8 + first
      let data = mesh.vertex_data
      @math3d.Vec3::new(data[at], data[at + 1], data[at + 2])
    }
    let normal = at(0, 3)
    assert_true((normal.length() - 1.0).abs() < 1.0e-9)
    for corner in [1, 2] {
      assert_true(normal.dot(at(corner, 0).sub(at(0, 0))).abs() < 1.0e-9)
    }
  }
}

///|
test "a node scaled to nothing comes back with its clip" {
  let model = triangle_model(
    (
      $|"nodes":[{"name":"flame","mesh":0,"scale":[0,0,0]}],
      $|"meshes":[{"primitives":[{"attributes":{"POSITION":0,"NORMAL":1}}]}],
      $|"accessors":[\{triangle_accessors}]
    ),
  )
  let rest = rest_pose(model)
  assert_eq(posed(model, 0, rest), Array::make(9, 0.0))
  rest[1] = rest[1].with_scale(@math3d.Vec3::one().scale(2.0))
  assert_eq(posed(model, 0, rest), [0.0, 0.0, 0.0, 2.0, 0.0, 0.0, 0.0, 2.0, 0.0])
}

///|
test "a clip moves the nodes of the scene, and a spline goes through its keys" {
  let model = triangle_model(
    (
      $|"nodes":[{"children":[2]},{"name":"elsewhere"},{"name":"lid","mesh":0}],
      $|"meshes":[{"primitives":[{"attributes":{"POSITION":0,"NORMAL":1}}]}],
      $|"animations":[{"name":"open","samplers":[
      $|  {"input":2,"output":3,"interpolation":"CUBICSPLINE"}],
      $| "channels":[{"sampler":0,"target":{"node":2,"path":"translation"}},
      $|  {"sampler":0,"target":{"node":1,"path":"translation"}}]}],
      $|"accessors":[\{triangle_accessors},
      $| {"bufferView":2,"componentType":5126,"count":2,"type":"SCALAR"},
      $| {"bufferView":2,"byteOffset":8,"componentType":5126,"count":6,"type":"VEC3"}]
    ),
    // Two times, then for each key the tangent before, the value and the one after.
    more=[
      0.0, 2.0, 9.0, 9.0, 9.0, 1.0, 2.0, 3.0, 9.0, 9.0, 9.0, 8.0, 8.0, 8.0, 4.0,
      5.0, 6.0, 8.0, 8.0, 8.0,
    ],
  )
  guard model.clips is [{ name: "open", channels: [channel], duration: 2.0, }] else {
    fail("one clip that moves one bone")
  }
  assert_eq(model.skeleton.bones[channel.node_index].name, "lid")
  assert_eq(channel.values, [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
}

///|
test "only parts with the picture that is read are textured" {
  let part = (material : Int32) => {
    "{\"attributes\":{\"POSITION\":0,\"NORMAL\":1},\"material\":\{material}}"
  }
  let picture = (texture : Int32) => {
    "{\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":\{texture}}}}"
  }
  let model = triangle_model(
    (
      $|"nodes":[{"mesh":0}],
      $|"meshes":[{"primitives":[\{part(0)},\{part(1)},\{part(2)},\{part(3)}]}],
      $|"materials":[{},\{picture(1)},\{picture(0)},\{picture(2)}],
      $|"textures":[{"source":0},{"source":1},{"source":1}],
      $|"accessors":[\{triangle_accessors}]
    ),
  )
  assert_eq(model.parts.map(part => part.textured), [false, true, false, true])
}

///|
test "a skin brings all of its meshes and materials, and leaves the others out" {
  let skinned = "{\"POSITION\":0,\"NORMAL\":1,\"JOINTS_0\":2,\"WEIGHTS_0\":3}"
  let bytes : Array[Double] = Array::makei(12, i => {
    if i % 4 == 0 {
      1.0
    } else {
      0.0
    }
  })
  let model = triangle_model(
    (
      $|"nodes":[{"children":[1,2,3,4]},{"name":"Hips"},{"mesh":0,"skin":0},
      $| {"mesh":1,"skin":0},{"mesh":2}],
      $|"skins":[{"joints":[1]}],
      $|"meshes":[{"primitives":[{"attributes":\{skinned},"material":0},
      $|  {"attributes":\{skinned},"material":1}]},
      $| {"primitives":[{"attributes":\{skinned},"material":0}]},
      $| {"primitives":[{"attributes":{"POSITION":0}}]}],
      $|"materials":[{},{"pbrMetallicRoughness":{"baseColorFactor":[0,1,0,1]}}],
      $|"accessors":[\{triangle_accessors},
      $| {"bufferView":2,"byteOffset":48,"componentType":5121,"count":3,"type":"VEC4"},
      $| {"bufferView":2,"componentType":5126,"count":3,"type":"VEC4"}]
    ),
    more=[..bytes, 0.0, 0.0, 0.0],
  )
  assert_true(model.skinned)
  assert_eq(model.parts.map(part => part.mesh.triangle_count()), [2, 1])
  assert_eq(model.parts.map(part => part.skin.vertex_count), [6, 3])
  assert_eq(model.parts.map(part => part.color.x), [1.0, 0.0])
}

///|
test "a mesh of another scene is left out, though it has the same skin" {
  let skinned = "{\"POSITION\":0,\"NORMAL\":1,\"JOINTS_0\":2,\"WEIGHTS_0\":3}"
  let model = triangle_model(
    (
      $|"nodes":[{"children":[2,3]},{"mesh":0,"skin":0},{"name":"Hips"},
      $| {"mesh":1,"skin":0}],
      $|"skins":[{"joints":[2]}],
      $|"meshes":[{"primitives":[{"attributes":\{skinned},"material":0}]},
      $| {"primitives":[{"attributes":\{skinned},"material":1}]}],
      $|"materials":[{},{"pbrMetallicRoughness":{"baseColorFactor":[0,1,0,1]}}],
      $|"accessors":[\{triangle_accessors},
      $| {"bufferView":2,"componentType":5121,"count":3,"type":"VEC4"},
      $| {"bufferView":2,"componentType":5126,"count":3,"type":"VEC4"}]
    ),
    more=Array::make(12, 0.0),
  )
  assert_true(model.skinned)
  assert_eq(model.parts.map(part => part.color.x), [0.0])
}
