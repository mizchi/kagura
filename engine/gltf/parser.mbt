///|
fn parse_accessor(obj : Json) -> GltfAccessor {
  {
    buffer_view: json_get_int(obj, "bufferView", 0),
    byte_offset: json_get_int(obj, "byteOffset", 0),
    component_type: json_get_int(obj, "componentType", 5126),
    count: json_get_int(obj, "count", 0),
    type_: json_get_string(obj, "type", "SCALAR"),
    normalized: match json_get(obj, "normalized") {
      Some(True) => true
      _ => false
    },
  }
}

///|
fn parse_buffer_view(obj : Json) -> GltfBufferView {
  let ext = match json_get(obj, "extensions") {
    Some(exts) =>
      match json_get(exts, "EXT_meshopt_compression") {
        Some(e) => Some(e)
        None => json_get(exts, "KHR_meshopt_compression")
      }
    None => None
  }
  let compressed = match ext {
    Some(e) =>
      Some({
        buffer: json_get_int(e, "buffer", 0),
        byte_offset: json_get_int(e, "byteOffset", 0),
        byte_length: json_get_int(e, "byteLength", 0),
        byte_stride: json_get_int(e, "byteStride", 0),
        count: json_get_int(e, "count", 0),
        mode: json_get_string(e, "mode", ""),
        filter: json_get_string(e, "filter", "NONE"),
      })
    None => None
  }
  {
    buffer: json_get_int(obj, "buffer", 0),
    byte_offset: json_get_int(obj, "byteOffset", 0),
    byte_stride: json_get_int(obj, "byteStride", 0),
    compressed,
  }
}

///|
fn parse_primitive(obj : Json) -> GltfPrimitive {
  let attributes : Map[String, Int32] = Map([])
  match json_get(obj, "attributes") {
    Some(Object(map)) => map.each(fn(k, v) { attributes[k] = json_int(v) })
    _ => ()
  }
  let indices = match json_get(obj, "indices") {
    Some(v) => json_int_opt(v)
    None => None
  }
  let material = match json_get(obj, "material") {
    Some(v) => json_int_opt(v)
    None => None
  }
  { attributes, indices, material, mode: json_get_int(obj, "mode", 4), }
}

///|
fn parse_mesh(obj : Json) -> GltfMesh {
  let primitives : Array[GltfPrimitive] = []
  for p in json_get_array(obj, "primitives") {
    primitives.push(parse_primitive(p))
  }
  { primitives, }
}

///|
fn parse_node(obj : Json) -> GltfNode {
  let name = json_get_string(obj, "name", "")
  let children : Array[Int32] = []
  for c in json_get_array(obj, "children") {
    children.push(json_int(c))
  }
  let t = json_get_array(obj, "translation")
  let translation = if t.length() >= 3 {
    @math3d.Vec3::new(json_double(t[0]), json_double(t[1]), json_double(t[2]))
  } else {
    @math3d.Vec3::zero()
  }
  let r = json_get_array(obj, "rotation")
  let rotation = if r.length() >= 4 {
    @math3d.Quaternion::new(
      json_double(r[0]),
      json_double(r[1]),
      json_double(r[2]),
      json_double(r[3]),
    )
  } else {
    @math3d.Quaternion::identity()
  }
  let s = json_get_array(obj, "scale")
  let scale = if s.length() >= 3 {
    @math3d.Vec3::new(json_double(s[0]), json_double(s[1]), json_double(s[2]))
  } else {
    @math3d.Vec3::one()
  }
  let mesh = match json_get(obj, "mesh") {
    Some(v) => json_int_opt(v)
    None => None
  }
  let skin = match json_get(obj, "skin") {
    Some(v) => json_int_opt(v)
    None => None
  }
  match parse_node_matrix(obj) {
    Some(t) =>
      {
        name,
        mesh,
        skin,
        children,
        translation: t.position,
        rotation: t.rotation,
        scale: t.scale,
      }
    None => { name, mesh, skin, children, translation, rotation, scale, }
  }
}

///|
/// glTF lets a node store its transform as a column-major `matrix` instead of
/// TRS. The spec requires it to be decomposable, but it may mirror.
fn parse_node_matrix(obj : Json) -> @transform3d.Transform3D? {
  let m = json_get_array(obj, "matrix")
  guard m.length() >= 16 else { return None }
  fn col(i : Int32, sign : Double) -> @math3d.Vec4 {
    @math3d.Vec4::new(
      json_double(m[i]) * sign,
      json_double(m[i + 1]) * sign,
      json_double(m[i + 2]) * sign,
      json_double(m[i + 3]) * sign,
    )
  }

  let matrix = @math3d.Mat4::from_cols(
    col(0, 1.0),
    col(4, 1.0),
    col(8, 1.0),
    col(12, 1.0),
  )
  guard matrix.determinant() < 0.0 else {
    return Some(@transform3d.Transform3D::from_mat4(matrix))
  }
  // A quaternion cannot mirror, so move the reflection into the X scale.
  let t = @transform3d.Transform3D::from_mat4(
    @math3d.Mat4::from_cols(
      col(0, -1.0),
      col(4, 1.0),
      col(8, 1.0),
      col(12, 1.0),
    ),
  )
  Some(
    @transform3d.Transform3D::from_components(
      t.position,
      t.rotation,
      @math3d.Vec3::new(-t.scale.x, t.scale.y, t.scale.z),
    ),
  )
}

///|
fn parse_scene(obj : Json) -> GltfScene {
  let nodes : Array[Int32] = []
  for n in json_get_array(obj, "nodes") {
    nodes.push(json_int(n))
  }
  { nodes, }
}

///|
fn parse_material(obj : Json) -> GltfMaterial {
  let mut color = @math3d.Vec4::new(1.0, 1.0, 1.0, 1.0)
  match json_get(obj, "pbrMetallicRoughness") {
    Some(pbr) => {
      let f = json_get_array(pbr, "baseColorFactor")
      if f.length() >= 4 {
        color = @math3d.Vec4::new(
          json_double(f[0]),
          json_double(f[1]),
          json_double(f[2]),
          json_double(f[3]),
        )
      }
    }
    None => ()
  }
  { base_color_factor: color, }
}

///|
fn parse_skin(obj : Json) -> GltfSkin {
  let joints : Array[Int32] = []
  for j in json_get_array(obj, "joints") {
    joints.push(json_int(j))
  }
  let ibm = match json_get(obj, "inverseBindMatrices") {
    Some(v) => json_int_opt(v)
    None => None
  }
  { joints, inverse_bind_matrices: ibm, }
}

///|
fn parse_anim_sampler(obj : Json) -> GltfAnimSampler {
  {
    input: json_get_int(obj, "input", 0),
    output: json_get_int(obj, "output", 0),
    interpolation: json_get_string(obj, "interpolation", "LINEAR"),
  }
}

///|
fn parse_anim_channel(obj : Json) -> GltfAnimChannel {
  let sampler = json_get_int(obj, "sampler", 0)
  let target_node = match json_get(obj, "target") {
    Some(t) => json_get_int(t, "node", 0)
    None => 0
  }
  let target_path = match json_get(obj, "target") {
    Some(t) => json_get_string(t, "path", "translation")
    None => "translation"
  }
  { sampler, target_node, target_path, }
}

///|
fn parse_animation(obj : Json) -> GltfAnimation {
  let name = json_get_string(obj, "name", "")
  let channels : Array[GltfAnimChannel] = []
  for c in json_get_array(obj, "channels") {
    channels.push(parse_anim_channel(c))
  }
  let samplers : Array[GltfAnimSampler] = []
  for s in json_get_array(obj, "samplers") {
    samplers.push(parse_anim_sampler(s))
  }
  { name, channels, samplers, }
}

///|
fn parse_document(root : Json) -> GltfDocument {
  let accessors : Array[GltfAccessor] = []
  for a in json_get_array(root, "accessors") {
    accessors.push(parse_accessor(a))
  }
  let buffer_views : Array[GltfBufferView] = []
  for bv in json_get_array(root, "bufferViews") {
    buffer_views.push(parse_buffer_view(bv))
  }
  let meshes : Array[GltfMesh] = []
  for m in json_get_array(root, "meshes") {
    meshes.push(parse_mesh(m))
  }
  let nodes : Array[GltfNode] = []
  for n in json_get_array(root, "nodes") {
    nodes.push(parse_node(n))
  }
  let scenes : Array[GltfScene] = []
  for s in json_get_array(root, "scenes") {
    scenes.push(parse_scene(s))
  }
  let materials : Array[GltfMaterial] = []
  for m in json_get_array(root, "materials") {
    materials.push(parse_material(m))
  }
  let skins : Array[GltfSkin] = []
  for s in json_get_array(root, "skins") {
    skins.push(parse_skin(s))
  }
  let animations : Array[GltfAnimation] = []
  for a in json_get_array(root, "animations") {
    animations.push(parse_animation(a))
  }
  let default_scene = json_get_int(root, "scene", 0)
  {
    accessors,
    buffer_views,
    meshes,
    nodes,
    scenes,
    materials,
    skins,
    animations,
    default_scene,
  }
}
