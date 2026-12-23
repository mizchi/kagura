// Procedural enemy models with skeletal animation
// Shared 12-joint biped plus spear, bow, string and arrow sockets.
// Each enemy kind gets a different mesh with unique proportions and decorations.

///|
let enemy_bone_count : Int32 = 16

///|
let enemy_walk_duration : Double = 0.72

///|
let enemy_walk_keyframes : Int32 = 18

// Per-kind mesh data (pre-built, shared across instances)

///|
struct EnemyMeshData {
  geometry : @scene3d.SkinnedMeshAsset
  parts : Array[EnemyMaterialPart]
}

// All enemy models

///|
struct EnemyModels {
  skeleton : @skeleton3d.Skeleton
  walk_player : @animation3d.AnimationPlayer
  local_poses : Array[@transform3d.Transform3D]
  mut cached_skinning_matrices : Array[@math3d.Mat4]
  mut skinning_cache_dirty : Bool
  mut skinning_cache_builds : Int32
  mut pose_generation : Int32
  basic : EnemyMeshData
  fast : EnemyMeshData
  tank : EnemyMeshData
  caster : EnemyMeshData
  ranged : EnemyMeshData
  boss : EnemyMeshData
  weapons : Array[EnemyWeaponSet]
  equipped_meshes : Map[Int32, EnemyMeshData]
  attack_clips : Array[@scene3d.BakedSkinningClip]
  attack_buckets : Map[Int32, EnemyRenderBuckets]
  active_attack_keys : Array[Int32]
  wolf : PoseRenderState
  zombie : PoseRenderState
  /// Enemies the current frame draws, as (index in the world, kind, model).
  drawn : Array[(Int32, @game.EnemyKind, @math3d.Mat4)]
}

///|
fn clone_vertex_data(data : Array[Double]) -> Array[Double] {
  let cloned : Array[Double] = Array::make(data.length(), 0.0)
  for i in 0..<data.length() {
    cloned[i] = data[i]
  }
  cloned
}

// A shared gait keeps material batches instanced while articulating every limb.

///|
fn build_enemy_walk_animation() -> @animation3d.AnimationClip {
  let channels : Array[@animation3d.AnimChannel] = []
  for joint in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11] {
    let times : Array[Double] = []
    let values : Array[Double] = []
    for k in 0..<enemy_walk_keyframes {
      let t = k.to_double() /
        (enemy_walk_keyframes - 1).to_double() *
        enemy_walk_duration
      let wave = @math.sin(t * 2.0 * @math.PI / enemy_walk_duration)
      let angle = match joint {
        1 => 0.06 * wave
        2 => -0.06 * wave
        3 => -0.24 * wave
        4 => -0.18 - 0.09 * wave
        5 => 0.24 * wave
        6 => -0.18 + 0.09 * wave
        7 => 0.36 * wave
        8 => 0.18 + 0.22 * @cmp.maximum(0.0, -wave)
        9 => -0.36 * wave
        10 => 0.18 + 0.22 * @cmp.maximum(0.0, wave)
        _ => 0.28 * wave
      }
      let axis = if joint == 1 || joint == 2 || joint == 11 {
        @math3d.Vec3::unit_y()
      } else {
        @math3d.Vec3::unit_x()
      }
      let q = @math3d.Quaternion::from_axis_angle(axis, angle)
      times.push(t)
      values.append([q.x, q.y, q.z, q.w])
    }
    channels.push({
      node_index: joint,
      target: @animation3d.Rotation,
      interpolation: @animation3d.Linear,
      times,
      values,
    })
  }
  channels.push({
    node_index: 15,
    target: @animation3d.Scale,
    interpolation: @animation3d.Step,
    times: [0.0],
    values: [0.0, 0.0, 0.0],
  })
  { name: "biped_walk", channels, duration: enemy_walk_duration, }
}

///|
fn EnemyModels::new() -> EnemyModels {
  let skeleton = shared_enemy_skeleton
  let attack_clips = shared_enemy_attack_clips
  let walk_clip = build_enemy_walk_animation()
  let walk_player = @animation3d.AnimationPlayer::new(walk_clip)
  walk_player.set_looping(true)
  walk_player.play()
  let local_poses : Array[@transform3d.Transform3D] = []
  for i in 0..<enemy_bone_count {
    local_poses.push(skeleton.bones[i].local_transform)
  }
  let basic = build_monster_mesh_data(@game.Goblin)
  let fast = build_monster_mesh_data(@game.Kobold)
  let tank = build_monster_mesh_data(@game.Goblin, armor=1)
  let caster = build_monster_mesh_data(@game.Skeleton)
  let ranged = caster
  let boss = build_monster_mesh_data(@game.Skeleton, armor=2)
  {
    skeleton,
    walk_player,
    local_poses,
    cached_skinning_matrices: [],
    skinning_cache_dirty: true,
    skinning_cache_builds: 0,
    pose_generation: 0,
    basic,
    fast,
    tank,
    ranged,
    caster,
    boss,
    weapons: shared_enemy_weapons,
    equipped_meshes: Map([]),
    attack_clips,
    attack_buckets: Map([]),
    active_attack_keys: [],
    wolf: { buckets: Map([]), active_keys: [], },
    zombie: { buckets: Map([]), active_keys: [], },
    drawn: [],
  }
}

///|
fn EnemyModels::update(self : EnemyModels, dt : Double) -> Unit {
  self.walk_player.update(dt)
  self.pose_generation += 1
  self.skinning_cache_dirty = true
}

///|
fn EnemyModels::get_mesh_data(
  self : EnemyModels,
  kind : @game.EnemyKind,
) -> EnemyMeshData {
  match kind {
    @game.Zombie => zombie_mesh
    @game.Wolf => wolf_mesh
    @game.Fast | @game.Exploder | @game.Teleporter => self.fast
    @game.Tank | @game.Berserker => self.tank
    @game.Ranged => self.ranged
    @game.Summoner | @game.Caster => self.caster
    @game.Boss => self.boss
    @game.Basic | @game.Swarm => self.basic
  }
}

///|
fn EnemyModels::compute_skinning(self : EnemyModels) -> Array[@math3d.Mat4] {
  if !self.skinning_cache_dirty {
    return self.cached_skinning_matrices
  }
  for i in 0..<enemy_bone_count {
    self.local_poses[i] = self.skeleton.bones[i].local_transform
  }
  let poses = self.walk_player.sample()
  for pose in poses {
    let idx = pose.node_index
    if idx >= 0 && idx < enemy_bone_count {
      match pose.rotation {
        Some(q) =>
          self.local_poses[idx] = self.local_poses[idx].with_rotation(q)
        None => ()
      }
      match pose.scale {
        Some(v) => self.local_poses[idx] = self.local_poses[idx].with_scale(v)
        None => ()
      }
      match pose.translation {
        Some(v) =>
          self.local_poses[idx] = self.local_poses[idx].with_position(v)
        None => ()
      }
    }
  }
  let world_transforms = self.skeleton.compute_world_transforms(
    self.local_poses,
  )
  self.cached_skinning_matrices = self.skeleton.compute_skinning_matrices(
    world_transforms,
  )
  self.skinning_cache_dirty = false
  self.skinning_cache_builds = self.skinning_cache_builds + 1
  self.cached_skinning_matrices
}

///|
fn EnemyModels::get_skinned_mesh(
  self : EnemyModels,
  kind : @game.EnemyKind,
) -> @mesh3d.Mesh3D {
  if kind == @game.Wolf {
    return wolf_mesh.geometry.skinned_mesh(
      self.pose_generation,
      wolf_rest_skinning,
    )
  }
  if kind == @game.Zombie {
    return zombie_mesh.geometry.skinned_mesh(0, zombie_skinning_for_key(0))
  }
  self.get_mesh_data(kind).geometry.skinned_mesh(
    self.pose_generation,
    self.compute_skinning(),
  )
}

///|
fn enemy_attack_clip_index(motion : @game.EnemyAttackMotion) -> Int32 {
  if motion == @game.Charge {
    return shared_enemy_weapons.length()
  }
  for i in 0..<shared_enemy_weapons.length() {
    if shared_enemy_weapons[i].motion == motion {
      return i
    }
  }
  -1
}

///|
fn build_enemy_skeleton() -> @skeleton3d.Skeleton {
  let skeleton = @procedural3d.build_biped_skeleton(
    @procedural3d.default_biped_proportions(),
  )
  skeleton.bones.push({
    name: "weapon",
    parent: 6,
    local_transform: @transform3d.Transform3D::from_position(
      @math3d.Vec3::new(0.085, -0.15, 0.115),
    ),
  })
  skeleton.inverse_bind_matrices.push(
    @math3d.Mat4::translation(-0.34, -0.36, -0.14),
  )
  for
    (name, parent, offset, bind) in [
      (
        "bow",
        4,
        @math3d.Vec3::new(-0.02, -0.16, 0.035),
        @math3d.Vec3::new(-0.275, 0.35, 0.06),
      ),
      (
        "bow_string",
        13,
        @math3d.Vec3::new(0.0, 0.0, -0.13),
        @math3d.Vec3::new(-0.275, 0.35, -0.07),
      ),
      (
        "nocked_arrow",
        14,
        @math3d.Vec3::zero(),
        @math3d.Vec3::new(-0.275, 0.35, -0.07),
      ),
    ] {
    skeleton.bones.push({
      name,
      parent,
      local_transform: @transform3d.Transform3D::from_position(offset),
    })
    skeleton.inverse_bind_matrices.push(
      @math3d.Mat4::translation(-bind.x, -bind.y, -bind.z),
    )
  }
  skeleton
}

///|
let shared_enemy_skeleton : @skeleton3d.Skeleton = build_enemy_skeleton()

///|
let shared_enemy_attack_clips : Array[@scene3d.BakedSkinningClip] = build_enemy_attack_clips()

///|
fn build_enemy_attack_clips() -> Array[@scene3d.BakedSkinningClip] {
  let clips = shared_enemy_weapons.map(weapon => {
    @scene3d.BakedSkinningClip::new(
      shared_enemy_skeleton,
      weapon.clip,
      weapon.bake_frames,
    )
  })
  clips.push(
    @scene3d.BakedSkinningClip::new(
      shared_enemy_skeleton, shared_enemy_charge_clip, 241,
    ),
  )
  clips
}

///|
let enemy_attack_pose_stride : Int32 = 241
