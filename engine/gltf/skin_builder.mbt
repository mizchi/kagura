///|
fn parent_nodes(doc : GltfDocument) -> Map[Int32, Int32] {
  let parents : Map[Int32, Int32] = Map([])
  for i, node in doc.nodes {
    for child in node.children {
      parents[child] = i
    }
  }
  parents
}

///|
/// The nodes behind a skeleton's bones: the skin's joints in their own order,
/// then the ancestors they hang from that are not joints. Exporters put axis
/// and unit conversion on those ancestors, so the pose is wrong without them.
fn skeleton_nodes(doc : GltfDocument, skin : GltfSkin) -> Array[Int32] {
  let parents = parent_nodes(doc)
  let nodes = skin.joints.copy()
  let seen : Map[Int32, Bool] = Map([])
  for joint in skin.joints {
    seen[joint] = true
  }
  for joint in skin.joints {
    let mut current = parents.get(joint)
    while current is Some(node) && !seen.contains(node) {
      seen[node] = true
      nodes.push(node)
      current = parents.get(node)
    }
  }
  nodes
}

///|
/// Build a Skeleton from a glTF skin definition. Bone `i` is joint `i` for
/// every joint of the skin; bones past them are the joints' other ancestors.
fn skeleton_from_gltf(
  doc : GltfDocument,
  skin_index : Int32,
  buffers : Array[Bytes],
) -> @skeleton3d.Skeleton raise GltfError {
  let skin = doc.skins[skin_index]
  let joint_count = skin.joints.length()
  // Read inverse bind matrices
  let ibms : Array[@math3d.Mat4] = []
  match skin.inverse_bind_matrices {
    Some(acc_idx) => {
      let floats = read_accessor_floats(doc, acc_idx, buffers)
      for i in 0..<joint_count {
        let off = i * 16
        // Column-major: elements[col*4+row]
        let c0 = @math3d.Vec4::new(
          floats[off],
          floats[off + 1],
          floats[off + 2],
          floats[off + 3],
        )
        let c1 = @math3d.Vec4::new(
          floats[off + 4],
          floats[off + 5],
          floats[off + 6],
          floats[off + 7],
        )
        let c2 = @math3d.Vec4::new(
          floats[off + 8],
          floats[off + 9],
          floats[off + 10],
          floats[off + 11],
        )
        let c3 = @math3d.Vec4::new(
          floats[off + 12],
          floats[off + 13],
          floats[off + 14],
          floats[off + 15],
        )
        ibms.push(@math3d.Mat4::from_cols(c0, c1, c2, c3))
      }
    }
    None =>
      for _i in 0..<joint_count {
        ibms.push(@math3d.Mat4::identity())
      }
  }
  let nodes = skeleton_nodes(doc, skin)
  while ibms.length() < nodes.length() {
    ibms.push(@math3d.Mat4::identity())
  }
  @skeleton3d.Skeleton::new(bones_from_nodes(doc, nodes), ibms)
}

///|
/// Bone `i` is node `nodes[i]`, in its rest pose. A node whose parent is not in
/// the list becomes a root.
fn bones_from_nodes(
  doc : GltfDocument,
  nodes : Array[Int32],
) -> Array[@skeleton3d.Bone] {
  let parents = parent_nodes(doc)
  let node_to_bone : Map[Int32, Int32] = Map([])
  for i, node in nodes {
    node_to_bone[node] = i
  }
  nodes.mapi((i, node_idx) => {
    let node = doc.nodes[node_idx]
    {
      name: if node.name == "" {
        "joint_" + i.to_string()
      } else {
        node.name
      },
      parent: match parents.get(node_idx) {
        Some(parent) => node_to_bone.get(parent).unwrap_or(-1)
        None => -1
      },
      local_transform: @transform3d.Transform3D::from_components(
        node.translation,
        node.rotation,
        node.scale,
      ),
    }
  })
}

///|
/// Four joints and weights per vertex. A primitive with more influence sets
/// (`JOINTS_1` and up) keeps each vertex's four heaviest, scaled back to a sum
/// of 1; reading only the first set would pull vertices toward the origin.
fn read_skin_influences(
  doc : GltfDocument,
  prim : GltfPrimitive,
  buffers : Array[Bytes],
) -> (Array[Int32], Array[Double]) raise GltfError {
  let joint_sets : Array[Array[Int32]] = []
  let weight_sets : Array[Array[Double]] = []
  while prim.attributes.contains("JOINTS_\{joint_sets.length()}") &&
        prim.attributes.contains("WEIGHTS_\{joint_sets.length()}") {
    let set = joint_sets.length()
    joint_sets.push(read_skin_joints_from_primitive(doc, prim, buffers, set~))
    weight_sets.push(read_skin_weights_from_primitive(doc, prim, buffers, set~))
  }
  if joint_sets.length() == 1 {
    return (joint_sets[0], weight_sets[0])
  }
  let joints : Array[Int32] = []
  let weights : Array[Double] = []
  for vertex in 0..<(joint_sets[0].length() / 4) {
    let influences : Array[(Double, Int32)] = []
    for set in 0..<joint_sets.length() {
      for i in (vertex * 4)..<(vertex * 4 + 4) {
        influences.push((weight_sets[set][i], joint_sets[set][i]))
      }
    }
    influences.sort_by((a, b) => b.0.compare(a.0))
    let mut total = 0.0
    for i in 0..<4 {
      total += influences[i].0
    }
    for i in 0..<4 {
      let (weight, joint) = influences[i]
      joints.push(joint)
      weights.push(if total > 0.0 { weight / total } else { weight })
    }
  }
  (joints, weights)
}

///|
/// Build SkinData for the first mesh that uses this skin. Its primitives are
/// joined in order, matching the vertices of the merged mesh in the scene graph.
fn skin_data_from_gltf(
  doc : GltfDocument,
  skin_index : Int32,
  buffers : Array[Bytes],
) -> @skeleton3d.SkinData? raise GltfError {
  // Find the mesh node that references this skin
  let mut mesh_idx : Int32? = None
  for node in doc.nodes {
    match (node.skin, node.mesh) {
      (Some(si), Some(mi)) =>
        if si == skin_index {
          mesh_idx = Some(mi)
          break
        }
      _ => ()
    }
  }
  let mi = match mesh_idx {
    Some(i) => i
    None => return None
  }
  let mesh = doc.meshes[mi]
  if mesh.primitives.is_empty() {
    return None
  }
  let joint_indices : Array[Int32] = []
  let weights : Array[Double] = []
  for prim in mesh.primitives {
    if !prim.attributes.contains("JOINTS_0") ||
      !prim.attributes.contains("WEIGHTS_0") {
      return None
    }
    let (prim_joints, prim_weights) = read_skin_influences(doc, prim, buffers)
    joint_indices.append(prim_joints)
    weights.append(prim_weights)
  }
  // JOINTS_0 indexes skin.joints, which are the skeleton's first bones.
  Some(@skeleton3d.SkinData::{
    joint_indices,
    weights,
    vertex_count: joint_indices.length() / 4,
  })
}

///|
/// Build AnimationClips from all glTF animations. Bone `i` is node `nodes[i]`;
/// what moves other nodes is left out.
fn animations_from_gltf(
  doc : GltfDocument,
  nodes : Array[Int32],
  buffers : Array[Bytes],
) -> Array[@animation3d.AnimationClip] raise GltfError {
  let node_to_bone : Map[Int32, Int32] = Map([])
  for i, node in nodes {
    node_to_bone[node] = i
  }
  let clips : Array[@animation3d.AnimationClip] = []
  for anim in doc.animations {
    let channels : Array[@animation3d.AnimChannel] = []
    let mut duration = 0.0
    for gltf_channel in anim.channels {
      // Only include channels targeting bones of this skeleton
      let joint_idx = match node_to_bone.get(gltf_channel.target_node) {
        Some(j) => j
        None => continue
      }
      let sampler = anim.samplers[gltf_channel.sampler]
      let times = read_accessor_floats(doc, sampler.input, buffers)
      let output = read_accessor_floats(doc, sampler.output, buffers)
      let values = if sampler.interpolation == "CUBICSPLINE" {
        without_tangents(output, times.length())
      } else {
        output
      }
      // Update duration
      for t in times {
        if t > duration {
          duration = t
        }
      }
      let target : @animation3d.ChannelTarget = match gltf_channel.target_path {
        "translation" => Translation
        "rotation" => Rotation
        "scale" => Scale
        _ => continue
      }
      let interpolation : @animation3d.Interpolation = match
        sampler.interpolation {
        "STEP" => Step
        _ => Linear
      }
      channels.push(@animation3d.AnimChannel::{
        node_index: joint_idx,
        target,
        interpolation,
        times,
        values,
      })
    }
    if channels.length() > 0 {
      clips.push(@animation3d.AnimationClip::{
        name: anim.name,
        channels,
        duration,
      })
    }
  }
  clips
}

///|
/// A cubic spline stores a tangent before and after each value. The values alone
/// are played as straight lines between the keys.
fn without_tangents(output : Array[Double], keys : Int32) -> Array[Double] {
  let width = if keys == 0 { 0 } else { output.length() / keys / 3 }
  Array::makei(keys * width, i => {
    output[i / width * width * 3 + width + i % width]
  })
}
