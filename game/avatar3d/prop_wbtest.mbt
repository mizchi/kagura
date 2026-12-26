///|
/// The lowest `size` bytes of a number, the lowest first.
fn push_number(out : Array[Byte], value : Int32, size : Int32) -> Unit {
  for i in 0..<size {
    out.push(((value >> (i * 8)) & 255).to_byte())
  }
}

///|
/// A GLB file: a header, the JSON and the binary buffer, each filled up to four
/// bytes.
fn glb(source : String, binary : Array[Byte]) -> Bytes {
  let text = [..source.iter().map(letter => letter.to_int().to_byte())]
  while text.length() % 4 != 0 {
    text.push(b' ')
  }
  let body = binary.copy()
  while body.length() % 4 != 0 {
    body.push(0)
  }
  let out : Array[Byte] = []
  let size = 28 + text.length() + body.length()
  for word in [0x46546C67, 2, size, text.length(), 0x4E4F534A] {
    push_number(out, word, 4)
  }
  out.append(text)
  for word in [body.length(), 0x004E4942] {
    push_number(out, word, 4)
  }
  out.append(body)
  Bytes::from_array(out)
}

///|
/// A chest without a skin, 1 wide, 0.6 high and 0.6 deep: a red box and a blue
/// lid, whose hinge is a node at the back. The clip `open` puts the lid upright.
/// `hidden` is a node below the chest that is only there when a clip shows it.
fn chest_glb(hidden~ : Bool = false) -> Bytes {
  let binary : Array[Byte] = []
  let push_floats = (values : Array[Double]) => {
    for value in values {
      push_number(binary, Float::from_double(value).reinterpret_as_int(), 4)
    }
  }
  // The corners of a box around the origin, x changing first.
  for i in 0..<8 {
    push_floats([1, 2, 4].map(bit => if (i & bit) == 0 { -0.5 } else { 0.5 }))
  }
  push_floats([0.0, 0.5])
  push_floats([
    0.0, 0.0, 0.0, 1.0, -0.7071067811865476, 0.0, 0.0, 0.7071067811865476,
  ])
  for
    corner in [
      0, 2, 3, 0, 3, 1, 4, 5, 7, 4, 7, 6, 0, 4, 6, 0, 6, 2, 1, 3, 7, 1, 7, 5, 0,
      1, 5, 0, 5, 4, 2, 6, 7, 2, 7, 3,
    ] {
    push_number(binary, corner, 2)
  }
  let (glows, glow) = if hidden {
    (
      ",4", ",{\"name\":\"glow\",\"mesh\":1,\"translation\":[0,0.3,0],\"scale\":[0,0,0]}",
    )
  } else {
    ("", "")
  }
  let source =
    $|{"asset":{"version":"2.0"},"buffers":[{"byteLength":\{binary.length()}}],
    $| "bufferViews":[{"buffer":0,"byteLength":96},
    $|  {"buffer":0,"byteOffset":96,"byteLength":40},
    $|  {"buffer":0,"byteOffset":136,"byteLength":72}],
    $| "accessors":[{"bufferView":0,"componentType":5126,"count":8,"type":"VEC3"},
    $|  {"bufferView":1,"componentType":5126,"count":2,"type":"SCALAR"},
    $|  {"bufferView":1,"byteOffset":8,"componentType":5126,"count":2,"type":"VEC4"},
    $|  {"bufferView":2,"componentType":5123,"count":36,"type":"SCALAR"}],
    $| "materials":[{"pbrMetallicRoughness":{"baseColorFactor":[1,0,0,1]}},
    $|  {"pbrMetallicRoughness":{"baseColorFactor":[0,0,1,1]}}],
    $| "meshes":[{"primitives":[{"attributes":{"POSITION":0},"indices":3,"material":0}]},
    $|  {"primitives":[{"attributes":{"POSITION":0},"indices":3,"material":1}]}],
    $| "scenes":[{"nodes":[0]}],
    $| "nodes":[{"name":"chest","translation":[5,0,0],"children":[1,2\{glows}]},
    $|  {"name":"box","mesh":0,"translation":[0,0.25,0],"scale":[1,0.5,0.6]},
    $|  {"name":"hinge","translation":[0,0.5,-0.3],"children":[3]},
    $|  {"name":"lid","mesh":1,"translation":[0,0.05,0.3],"scale":[1,0.1,0.6]}\{glow}],
    $| "animations":[{"name":"open","samplers":[{"input":1,"output":2}],
    $|  "channels":[{"sampler":0,"target":{"node":2,"path":"rotation"}}]}]}
  glb(source, binary)
}

///|
let prop_list : String =
  #|{"version":1,
  #| "characters":[{"id":"chest","model":"./chest.glb","height":0.6}],
  #| "cast":{"treasure":{"character":"chest","height":1.2,"width":2.0,"depth":1.2,"color":"#808080"}}}

///|
fn treasure(
  library? : MotionLibrary,
  hidden~ : Bool = false,
) -> (Role, Avatar) raise {
  let (specs, cast) = (parse_character_list(prop_list), parse_cast(prop_list))
  let model = Avatar::from_glb(
    chest_glb(hidden~),
    specs[0],
    library?,
    image_id=7,
  )
  (cast[0], cast[0].dress(model))
}

///|
/// The box around everything that is drawn, with the thing standing at `position`.
fn drawn(
  avatar : Avatar,
  position : @math3d.Vec3,
) -> (@math3d.Vec3, @math3d.Vec3) raise {
  let root = @scene3d.SceneRoot::new()
  root.render(avatar.view(key="treasure", position~))
  let mut low = @math3d.Vec3::one().scale(1.0e30)
  let mut high = low.negate()
  for node in root.snapshot().nodes {
    guard node.box is Some({ center, half_extents, .. }) else { continue }
    let (from, to) = (center.sub(half_extents), center.add(half_extents))
    low = @math3d.Vec3::new(
      low.x.min(from.x),
      low.y.min(from.y),
      low.z.min(from.z),
    )
    high = @math3d.Vec3::new(
      high.x.max(to.x),
      high.y.max(to.y),
      high.z.max(to.z),
    )
  }
  (low, high)
}

///|
fn assert_near(
  at : @math3d.Vec3,
  x : Double,
  y : Double,
  z : Double,
) -> Unit raise {
  if at.distance(@math3d.Vec3::new(x, y, z)) > 1.0e-6 {
    fail("\{at.x}, \{at.y}, \{at.z} is not \{x}, \{y}, \{z}")
  }
}

///|
test "a model without bones takes over a part in its size, place and own colours" {
  let (role, chest) = treasure()
  assert_false(chest.is_stand_in())
  let place = @math3d.Vec3::new(3.0, 1.0, -2.0)
  // The block that stood there before fills the same box. What is hidden at
  // first does not count.
  for body in [role.block(), chest, treasure(hidden=true).1] {
    guard body.view(key="treasure", position=place) is Element(_, _, node, _) else {
      fail("no node")
    }
    // Where scripts look for it, whoever plays the part.
    assert_near(node.transform.position, 3.0, 1.0, -2.0)
    let (low, high) = drawn(body, place)
    assert_near(low, 2.0, 1.0, -2.6)
    assert_near(high, 4.0, 2.2, -1.4)
  }
  assert_eq(chest.head(), 0.85 * 1.2)
  // One mesh for each material. None has a picture, so none asks for one.
  assert_eq(chest.parts.map(part => part.material.color.x), [1.0, 0.0])
  assert_eq(chest.parts.map(part => part.material.src_image_id), [-1, -1])
  // As a stand-in it would be painted all over.
  let grey = chest.variant(color=role.color)
  assert_eq(grey.parts.map(part => part.material.color.x), [
    role.color.x,
    role.color.x,
  ])
}

///|
test "the nodes of a model without bones move by its own clips" {
  let (_, chest) = treasure()
  let still = @math3d.Vec3::zero()
  run_for(chest, 60, still, true)
  assert_near(drawn(chest, still).1, 1.0, 1.2, 0.6)
  assert_true(chest.play("open", playback=Hold))
  run_for(chest, 60, still, true)
  assert_eq(chest.playing(), Some("open"))
  // The lid was 1.2 deep and now stands upright on the box, which is 1 high.
  let (low, high) = drawn(chest, still)
  assert_near(low, -1.0, 0.0, -0.8)
  assert_near(high, 1.0, 2.2, 0.6)
  chest.stop()
  run_for(chest, 60, still, true)
  assert_near(drawn(chest, still).1, 1.0, 1.2, 0.6)
  // An action moves all of a thing, as there are no legs to keep walking.
  chest.act(@math3d.Vec3::unit_z(), motion="open")
  run_for(chest, 12, still, true)
  assert_true(drawn(chest, still).1.y > 1.3)
}

///|
test "standing still asks nothing of a thing, and moving its vertices either" {
  let (_, chest) = treasure()
  let still = @math3d.Vec3::zero()
  run_for(chest, 30, still, true)
  assert_eq(chest.missing(), [])
  let built = () => chest.parts.map(part => part.asset.cpu_skin_count())
  let before = built()
  run_for(chest, 60, still, true)
  assert_eq(built(), before)
  ignore(chest.play("open", playback=Hold))
  run_for(chest, 60, still, true)
  let opened = built()
  assert_true(opened[0] > before[0])
  // An open lid that stays open costs nothing either.
  run_for(chest, 60, still, true)
  assert_eq(built(), opened)
}

///|
test "motions of a body are missing from a thing, also when a library has them" {
  let skeleton = @skeleton3d.Skeleton::new([bone("Hips", -1, 1.0)], [
    @math3d.Mat4::identity(),
  ])
  let talk = clip("talk", 0, [0.0, 1.0], [0.0, 0.0, 0.0, 1.0, 0.0, 0.0])
  let library = { skeleton, clips: Map([("talk", talk)]), }
  let (_, chest) = treasure(library~)
  assert_false(chest.play("talk"))
  assert_true(chest.play("open"))
  run_for(chest, 60, @math3d.Vec3::new(0.0, 0.0, 1.0), true)
  assert_eq(chest.missing(), ["talk", "walk"])
}

///|
test "a file that shows nothing is refused by the name of its character" {
  let spec = parse_character_list(prop_list)[0]
  let empty = glb("{\"asset\":{\"version\":\"2.0\"}}", [])
  for
    pair in [
      (b"glTF", "chest: the model could not be read"),
      (empty, "chest: the model has no mesh"),
    ] {
    let (data, reason) = pair
    let said = try Avatar::from_glb(data, spec) catch {
      AvatarError(text) => text
    } noraise {
      _ => "nothing"
    }
    assert_eq(said, reason)
  }
}
