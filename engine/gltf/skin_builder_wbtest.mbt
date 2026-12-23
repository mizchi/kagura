///|
/// `Armature` turns +Z up into +Y up and carries the scale; the child joint is
/// listed before its parent, which glTF allows.
let armature_json =
  #|{"asset":{"version":"2.0"},"scene":0,"scenes":[{"nodes":[0]}],
  #| "nodes":[
  #|  {"name":"Scene","children":[1]},
  #|  {"name":"Armature","children":[2],"scale":[2,2,2],
  #|   "rotation":[-0.7071067811865476,0,0,0.7071067811865476]},
  #|  {"name":"Hips","children":[3],"translation":[0,0,1]},
  #|  {"name":"Spine","translation":[0,0,1]}],
  #| "skins":[{"joints":[3,2]}]}

///|
test "skeleton keeps the transforms above its root joint" {
  let (_, skeleton, _, _) = skinned_scene_from_gltf(armature_json, [])
  guard skeleton is Some(skeleton) else { fail("no skeleton") }
  assert_eq(skeleton.bones.map(bone => bone.name), [
    "Spine", "Hips", "Armature", "Scene",
  ])
  assert_eq(skeleton.bones.map(bone => bone.parent), [1, 2, 3, -1])
  let world = skeleton.compute_world_transforms(
    skeleton.bones.map(bone => bone.local_transform),
  )
  // (0, 0, 2) in the armature is 4 up in the scene.
  assert_true(
    world[0]
    .mul_vec4(@math3d.Vec4::new(0.0, 0.0, 0.0, 1.0))
    .to_vec3()
    .distance(@math3d.Vec3::new(0.0, 4.0, 0.0)) <
    1.0e-6,
  )
}

///|
test "eight influences are reduced to the four heaviest" {
  // One vertex: joints 0..7 as bytes, then the weights
  // 0.1, 0.2, 0.05, 0.05, 0.3, 0.2, 0.06, 0.04 as floats.
  let buffer = b"\x00\x01\x02\x03\x04\x05\x06\x07\xcd\xcc\xcc\x3d\xcd\xcc\x4c\x3e\xcd\xcc\x4c\x3d\xcd\xcc\x4c\x3d\x9a\x99\x99\x3e\xcd\xcc\x4c\x3e\x8f\xc2\x75\x3d\x0a\xd7\x23\x3d"
  let json =
    #|{"asset":{"version":"2.0"},"scene":0,"scenes":[{"nodes":[0,1]}],
    #| "buffers":[{"byteLength":40}],
    #| "bufferViews":[{"buffer":0,"byteOffset":0,"byteLength":8},
    #|  {"buffer":0,"byteOffset":8,"byteLength":32}],
    #| "accessors":[
    #|  {"bufferView":0,"byteOffset":0,"componentType":5121,"count":1,"type":"VEC4"},
    #|  {"bufferView":0,"byteOffset":4,"componentType":5121,"count":1,"type":"VEC4"},
    #|  {"bufferView":1,"byteOffset":0,"componentType":5126,"count":1,"type":"VEC4"},
    #|  {"bufferView":1,"byteOffset":16,"componentType":5126,"count":1,"type":"VEC4"},
    #|  {"bufferView":1,"byteOffset":0,"componentType":5126,"count":1,"type":"VEC3"}],
    #| "meshes":[{"primitives":[{"attributes":{"POSITION":4,"JOINTS_0":0,
    #|  "JOINTS_1":1,"WEIGHTS_0":2,"WEIGHTS_1":3}}]}],
    #| "nodes":[{"mesh":0,"skin":0},{}],"skins":[{"joints":[1]}]}
  let (_, _, _, skin) = skinned_scene_from_gltf(json, [buffer])
  guard skin is Some(skin) else { fail("no skin") }
  assert_eq(skin.vertex_count, 1)
  assert_eq(skin.joint_indices[0], 4)
  assert_eq(skin.joint_indices[3], 0)
  assert_true((skin.weights[0] - 0.375).abs() < 1.0e-6)
  assert_true(
    (skin.weights.fold(init=0.0, (a, b) => a + b) - 1.0).abs() < 1.0e-6,
  )
}
