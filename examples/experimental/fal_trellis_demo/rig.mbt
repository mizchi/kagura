///|
/// A rigged GLB posed on the CPU, so the bone count is not limited by the
/// 64-bone palette of the skinned shader.
struct RiggedModel {
  skeleton : @skeleton3d.Skeleton
  asset : @scene3d.SkinnedMeshAsset
  player : @animation3d.AnimationPlayer?
  node_id : Int32
  mut revision : Int32
}

///|
/// Pose the skinned mesh of `graph` and keep only that node in it. `None` when
/// the GLB has no usable skin. A dragon without clips gets a wing beat. `clip`
/// picks an animation; out of range means the rest pose.
fn RiggedModel::load(
  graph : @scene3d.SceneGraph,
  skeleton : @skeleton3d.Skeleton?,
  clips : Array[@animation3d.AnimationClip],
  skin : @skeleton3d.SkinData?,
  clip~ : Int32 = 0,
) -> RiggedModel? {
  guard (skeleton, skin) is (Some(skeleton), Some(skin)) else { return None }
  let clips = if clips.is_empty() {
    @avatar3d.winged_motions(skeleton)
    .get(Jump)
    .map(clip => [clip])
    .unwrap_or([])
  } else {
    clips
  }
  let mut found : @scene3d.SceneNode? = None
  for _, node in graph.nodes {
    if node.mesh is Some(mesh) && mesh.vertex_count() == skin.vertex_count {
      found = Some(node)
      break
    }
  }
  guard found is Some({ mesh: Some(mesh), .. } as source) else { return None }
  // glTF places a skinned mesh by its joints alone and ignores its own node.
  graph.nodes.clear()
  graph.roots.clear()
  let node_id = graph.add_node(
    @scene3d.scene_node(
      mesh=Some(mesh),
      color=source.color,
      material=source.material,
    ),
  )
  let model = {
    skeleton,
    asset: @scene3d.SkinnedMeshAsset::new(mesh, skin),
    player: clips.get(clip).map(@animation3d.AnimationPlayer::new),
    node_id,
    revision: 0,
  }
  model.pose(graph)
  Some(model)
}

///|
fn RiggedModel::pose(self : RiggedModel, graph : @scene3d.SceneGraph) -> Unit {
  let poses = self.skeleton.bones.map(bone => bone.local_transform)
  if self.player is Some(player) {
    @animation3d.apply_node_poses(poses, player.sample())
  }
  let skinning = self.skeleton.compute_skinning_matrices(
    self.skeleton.compute_world_transforms(poses),
  )
  self.revision += 1
  let mesh = self.asset.skinned_mesh(self.revision, skinning)
  if graph.get_node(self.node_id) is Some(node) {
    graph.set_node(self.node_id, { ..node, mesh: Some(mesh), })
  }
}

///|
fn RiggedModel::seek(
  self : RiggedModel,
  graph : @scene3d.SceneGraph,
  seconds : Double,
) -> Unit {
  if self.player is Some(player) {
    player.set_time(seconds)
    self.pose(graph)
  }
}

///|
fn RiggedModel::advance(
  self : RiggedModel,
  graph : @scene3d.SceneGraph,
  seconds : Double,
) -> Unit {
  if self.player is Some(player) {
    player.update(seconds)
    self.pose(graph)
  }
}
