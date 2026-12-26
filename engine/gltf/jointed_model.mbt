///|
/// A model that can be posed. Its meshes follow the bones of a skin; in a model
/// without one, such as a chest with a lid, every node of the scene is a bone
/// and carries its own meshes. There, bone 0 is the scene: it carries the nodes,
/// and no clip moves it.
pub struct JointedModel {
  skeleton : @skeleton3d.Skeleton
  clips : Array[@animation3d.AnimationClip]
  parts : Array[ModelPart]
  /// Whether the model has a skin.
  skinned : Bool
}

///|
/// All that is drawn with one material.
pub struct ModelPart {
  mesh : @mesh3d.Mesh3D
  skin : @skeleton3d.SkinData
  color : @math3d.Vec4
  /// Whether `base_color_image` is the picture on it. A part with a picture of
  /// its own has only its color.
  textured : Bool
}

///|
/// Load the meshes of a scene that share the skin of the first one with a skin, or
/// the whole scene when none has. A model without meshes has no parts.
pub fn jointed_model_from_gltf(
  source : String,
  buffers : Array[Bytes],
  scene_index? : Int32,
) -> JointedModel raise GltfError {
  let root = @json.parse(source) catch {
    _ => raise GltfError::ParseError("invalid JSON")
  }
  let (doc, buffers) = decompress_buffer_views(parse_document(root), buffers)
  let parts = PartList::new(root, doc)
  let nodes = scene_nodes(doc, scene_index.unwrap_or(doc.default_scene))
  let bound = nodes
    .iter()
    .map(node => doc.nodes[node])
    .find_first(node => node.skin is Some(_) && node.mesh is Some(_))
  if bound is Some({ skin: Some(skin), .. }) && doc.skins.get(skin) is Some(_) {
    let drawn : Map[Int32, Bool] = Map([])
    for node in nodes {
      let node = doc.nodes[node]
      guard node.skin == Some(skin) &&
        node.mesh is Some(index) &&
        !drawn.contains(index) else {
        continue
      }
      drawn[index] = true
      for prim in doc.meshes[index].primitives {
        parts.part(prim).add_skinned(doc, prim, buffers)
      }
    }
    return {
      skeleton: skeleton_from_gltf(doc, skin, buffers),
      clips: animations_from_gltf(
        doc,
        skeleton_nodes(doc, doc.skins[skin]),
        buffers,
      ),
      parts: parts.finish(),
      skinned: true,
    }
  }
  let bones : Array[@skeleton3d.Bone] = [
    {
      name: "scene",
      parent: -1,
      local_transform: @transform3d.Transform3D::new(),
    },
  ]
  for bone in bones_from_nodes(doc, nodes) {
    bones.push({ ..bone, parent: bone.parent + 1, })
  }
  let rest = @skeleton3d.Skeleton::new(
    bones,
    bones.map(_ => @math3d.Mat4::identity()),
  ).compute_world_transforms(bones.map(bone => bone.local_transform))
  // The meshes are moved to where they rest. There the turn of a surface is
  // exact, also below a node that stretches or mirrors.
  let places = rest.map(Place::new)
  for i, node in nodes {
    guard doc.nodes[node].mesh is Some(index) else { continue }
    for prim in doc.meshes[index].primitives {
      parts.part(prim).add_rigid(doc, prim, buffers, i + 1, places[i + 1])
    }
  }
  {
    skeleton: @skeleton3d.Skeleton::new(
      bones,
      places.map(place => place.inverse.unwrap_or(@math3d.Mat4::identity())),
    ),
    clips: animations_from_gltf(doc, [-1, ..nodes], buffers),
    parts: parts.finish(),
    skinned: false,
  }
}

///|
/// The nodes of a scene, each after its parent.
fn scene_nodes(doc : GltfDocument, scene_index : Int32) -> Array[Int32] {
  let nodes : Array[Int32] = []
  let seen : Map[Int32, Bool] = Map([])
  fn visit(node : Int32) -> Unit {
    guard node >= 0 && node < doc.nodes.length() && !seen.contains(node) else {
      return
    }
    seen[node] = true
    nodes.push(node)
    doc.nodes[node].children.each(visit)
  }

  if doc.scenes.get(scene_index) is Some(scene) {
    scene.nodes.each(visit)
  }
  nodes
}

///|
/// Where a node puts its mesh while the model rests.
priv struct Place {
  world : @math3d.Mat4
  /// `None` when the node is scaled to nothing. Its mesh stays in the space of
  /// the node, for a clip to bring it back to size.
  inverse : @math3d.Mat4?
  mirrored : Bool
}

///|
fn Place::new(world : @math3d.Mat4) -> Place {
  let volume = world.determinant()
  {
    world,
    // `Mat4::inverse` answers with the identity below this.
    inverse: if volume.abs() < 1.0e-12 {
      None
    } else {
      Some(world.inverse())
    },
    mirrored: volume < 0.0,
  }
}

///|
/// The parts of a model while its primitives are read.
priv struct PartList {
  drafts : Map[Int32, PartDraft] // by material, -1 without one
  colors : Array[@math3d.Vec4]
  textured : Array[Bool]
}

///|
priv struct PartDraft {
  vertices : Array[Double]
  indices : Array[Int32]
  joints : Array[Int32]
  weights : Array[Double]
}

///|
fn PartList::new(root : Json, doc : GltfDocument) -> PartList {
  let textures = json_get_array(root, "textures")
  let images = json_get_array(root, "materials").map(material => {
    color_image_index(material, textures)
  })
  // The one that `base_color_image` returns.
  let first = images.iter().find_first(image => image is Some(_)).flatten()
  {
    drafts: Map([]),
    colors: doc.materials.map(material => material.base_color_factor),
    textured: images.map(image => image is Some(_) && image == first),
  }
}

///|
fn PartList::part(self : PartList, prim : GltfPrimitive) -> PartDraft {
  let material = prim.material.unwrap_or(-1)
  match self.drafts.get(material) {
    Some(draft) => draft
    None => {
      let draft = { vertices: [], indices: [], joints: [], weights: [], }
      self.drafts[material] = draft
      draft
    }
  }
}

///|
/// The parts in the order in which their materials first came up.
fn PartList::finish(self : PartList) -> Array[ModelPart] {
  let parts : Array[ModelPart] = []
  for material, draft in self.drafts {
    if draft.indices.is_empty() {
      continue
    }
    parts.push({
      mesh: @mesh3d.Mesh3D::new(draft.vertices, draft.indices),
      skin: {
        joint_indices: draft.joints,
        weights: draft.weights,
        vertex_count: draft.joints.length() / 4,
      },
      color: self.colors
      .get(material)
      .unwrap_or(@math3d.Vec4::new(1.0, 1.0, 1.0, 1.0)),
      textured: self.textured.get(material).unwrap_or(false),
    })
  }
  parts
}

///|
fn PartDraft::add_skinned(
  self : PartDraft,
  doc : GltfDocument,
  prim : GltfPrimitive,
  buffers : Array[Bytes],
) -> Unit raise GltfError {
  for attribute in ["JOINTS_0", "WEIGHTS_0"] {
    if !prim.attributes.contains(attribute) {
      raise GltfError::MissingAttribute(attribute)
    }
  }
  let mesh = build_mesh_from_primitive(doc, prim, buffers)
  let (joints, weights) = read_skin_influences(doc, prim, buffers)
  let first = self.vertices.length() / @mesh3d.vertex3d_stride
  self.vertices.append(mesh.vertex_data)
  self.indices.append(mesh.indices.map(index => index + first))
  self.joints.append(joints)
  self.weights.append(weights)
}

///|
fn PartDraft::add_rigid(
  self : PartDraft,
  doc : GltfDocument,
  prim : GltfPrimitive,
  buffers : Array[Bytes],
  bone : Int32,
  place : Place,
) -> Unit raise GltfError {
  let mesh = build_mesh_from_primitive(doc, prim, buffers)
  let first = self.vertices.length() / @mesh3d.vertex3d_stride
  let data = mesh.vertex_data
  for vertex in 0..<mesh.vertex_count() {
    let at = vertex * @mesh3d.vertex3d_stride
    if place.inverse is Some(inverse) {
      let (m, n) = (place.world.elements, inverse.elements)
      let (x, y, z) = (data[at], data[at + 1], data[at + 2])
      for row in 0..<3 {
        self.vertices.push(
          m[row] * x + m[row + 4] * y + m[row + 8] * z + m[row + 12],
        )
      }
      let (x, y, z) = (data[at + 3], data[at + 4], data[at + 5])
      let turned = Array::makei(3, row => {
        n[row * 4] * x + n[row * 4 + 1] * y + n[row * 4 + 2] * z
      })
      let length = (turned[0] * turned[0] +
      turned[1] * turned[1] +
      turned[2] * turned[2]).sqrt()
      for value in turned {
        self.vertices.push(if length > 0.0 { value / length } else { value })
      }
      self.vertices.append([data[at + 6], data[at + 7]])
    } else {
      self.vertices.append(data[at:at + @mesh3d.vertex3d_stride].to_owned())
    }
    self.joints.append([bone, 0, 0, 0])
    self.weights.append([1.0, 0.0, 0.0, 0.0])
  }
  // Mirroring turns a triangle over, and the back of one is not drawn.
  for i in 0..<mesh.triangle_count() {
    let corners = [
      mesh.indices[i * 3],
      mesh.indices[i * 3 + 1],
      mesh.indices[i * 3 + 2],
    ]
    if place.mirrored {
      corners.swap(1, 2)
    }
    self.indices.append(corners.map(index => index + first))
  }
}
