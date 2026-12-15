// Hunter rig contract: metres, Y up, +Z forward. Rigid joints, parent before child.
// Geometry and palette live in hunter_model.mbt; motion never edits the bind mesh.

///|
let char_num_bones : Int32 = 17

///|
let run_anim_duration : Double = 0.48

///|
#derive(Eq, Debug)
enum CharAnimState {
  Idle
  Attacking
  Charging
  Guarding
  Whirling
  Casting(@game.HunterArtKind)
  Running
  Hurt
  Dodging
}

///|
pub extend CharAnimState with @moonbitlang/core/debug.Debug::{to_repr}

///|
struct CharacterModel {
  skeleton : @skeleton3d.Skeleton
  species : CharacterSpecies
  body_parts : Array[CharacterPart]
  mut outfit : CharacterOutfit
  mut appearance_builds : Int32
  mut weapon : HunterWeaponSet
  equipped_cache : Map[Int32, CharacterEquippedMesh]
  charge_player : @animation3d.AnimationPlayer
  mut attack_player : @animation3d.AnimationPlayer?
  // Composed once for rendering, preserving shared material batches.
  mut parts : Array[CharacterPart]
  // Combined mesh is kept for geometry inspection and existing tooling.
  mut bind_mesh : @mesh3d.Mesh3D
  mut skin_data : @skeleton3d.SkinData
  mut packed_vertex_data : Array[Double]
  mut anim_state : CharAnimState
  mut moving : Bool
  mut time : Double
  mut action_time : Double
  mut attack_count : Int32
  mut dodge_count : Int32
  mut cleaver_combo : @game.CleaverComboStep
  mut attack_side : Double
  local_poses : Array[@transform3d.Transform3D]
  mut cached_skinning_matrices : Array[@math3d.Mat4]
  mut skinning_cache_dirty : Bool
  mut skinning_cache_builds : Int32
}

///|
fn build_character_skeleton(authored~ : Bool = false) -> @skeleton3d.Skeleton {
  // World-space rest anchors: root, chest, R arm/forearm/weapon, head,
  // L arm/forearm, L thigh/shin, R thigh/shin, coat tails L/R.
  let anchors = [
    ("root", -1, 0.0, 0.0, 0.0),
    ("torso", 0, 0.0, 1.02, 0.0),
    ("r_upper_arm", 1, 0.24, 1.225, 0.0),
    ("r_forearm", 2, 0.30, 0.936, 0.02),
    ("sword", 3, 0.33, 0.68, 0.08),
    ("head", 1, 0.0, 1.31, 0.0),
    ("l_upper_arm", 1, -0.24, 1.225, 0.0),
    ("l_forearm", 6, -0.30, 0.936, 0.02),
    ("l_thigh", 0, -0.115, 0.765, 0.0),
    ("l_shin", 8, -0.115, 0.4, 0.0),
    ("r_thigh", 0, 0.115, 0.765, 0.0),
    ("r_shin", 10, 0.115, 0.4, 0.0),
    ("coat_l", 1, -0.12, 0.89, -0.14),
    ("coat_r", 1, 0.12, 0.89, -0.14),
    ("bow", 7, -0.32, 0.65, 0.08),
    ("bow_string", 14, -0.32, 0.65, -0.05),
    ("nocked_arrow", 15, -0.32, 0.65, -0.05),
  ]
  let bones : Array[@skeleton3d.Bone] = []
  let ibms : Array[@math3d.Mat4] = []
  for (name, parent, x, y, z) in anchors {
    let x = if authored { x } else { -x }
    let pos = @math3d.Vec3::new(x, y, z)
    let parent_pos = if parent < 0 {
      @math3d.Vec3::zero()
    } else {
      let (_, _, px, py, pz) = anchors[parent]
      @math3d.Vec3::new(if authored { px } else { -px }, py, pz)
    }
    bones.push({
      name,
      parent,
      local_transform: @transform3d.Transform3D::from_position(
        pos.sub(parent_pos),
      ),
    })
    ibms.push(@math3d.Mat4::translation(-x, -y, -z))
  }
  @skeleton3d.Skeleton::new(bones, ibms)
}

///|
fn CharacterModel::new(species~ : CharacterSpecies = Human) -> CharacterModel {
  let skeleton = build_character_skeleton()
  let outfit = CharacterOutfit::starter()
  let body_parts = character_base_parts.copy()
  body_parts.append(character_head_parts(species))
  let weapon = shared_hunter_weapon_sets[0]
  let parts = character_outfit_parts(species, outfit)
  parts.append(weapon.parts)
  let (bind_mesh, skin_data) = combine_hunter_parts(parts)
  let packed_vertex_data = @skeleton3d.build_skinned_vertex_data(
    bind_mesh, skin_data,
  )
  {
    skeleton,
    body_parts,
    species,
    outfit,
    appearance_builds: 1,
    weapon,
    equipped_cache: Map([
      (
        outfit.key() * 5,
        { parts, mesh: bind_mesh, skin: skin_data, packed: packed_vertex_data, },
      ),
    ]),
    attack_player: None,
    charge_player: @animation3d.AnimationPlayer::new(shared_hunter_charge_clip),
    parts,
    bind_mesh,
    skin_data,
    packed_vertex_data,
    anim_state: Idle,
    moving: false,
    time: 0.0,
    action_time: 0.0,
    cleaver_combo: @game.Opening,
    attack_side: 1.0,
    attack_count: 0,
    dodge_count: 0,
    local_poses: skeleton.bones.map(fn(b) { b.local_transform }),
    cached_skinning_matrices: [],
    skinning_cache_dirty: true,
    skinning_cache_builds: 0,
  }
}

///|
fn CharacterModel::trigger_attack(
  self : CharacterModel,
  combo~ : @game.CleaverComboStep = @game.Opening,
) -> Unit {
  if self.anim_state == Dodging {
    return
  }
  self.attack_count += 1
  self.cleaver_combo = combo
  self.attack_side = if self.weapon.kind == @game.Cleaver {
    if combo == @game.Return {
      1.0
    } else {
      -1.0
    }
  } else {
    -self.attack_side
  }
  self.anim_state = Attacking
  self.action_time = 0.0
  self.skinning_cache_dirty = true
}

///|
fn CharacterModel::trigger_hurt(self : CharacterModel) -> Unit {
  if self.anim_state == Dodging ||
    self.anim_state == Attacking ||
    self.anim_state == Charging {
    return
  }
  self.anim_state = Hurt
  self.action_time = 0.0
  self.skinning_cache_dirty = true
}

///|
fn CharacterModel::trigger_dodge(self : CharacterModel) -> Unit {
  self.dodge_count += 1
  self.anim_state = Dodging
  self.action_time = 0.0
  self.skinning_cache_dirty = true
}

///|
fn CharacterModel::set_moving(self : CharacterModel, moving : Bool) -> Unit {
  self.moving = moving
  if self.anim_state == Idle || self.anim_state == Running {
    self.anim_state = if moving { Running } else { Idle }
  }
  self.skinning_cache_dirty = true
}

///|
fn CharacterModel::update(self : CharacterModel, dt : Double) -> Unit {
  self.time += dt
  self.action_time += dt
  let duration = match self.anim_state {
    Charging => @game.player_charge_profile.duration().to_double() / 60.0
    Attacking => self.attack_duration()
    Hurt => 0.24
    Dodging => 0.24
    _ => -1.0
  }
  if duration > 0.0 && self.action_time >= duration {
    self.anim_state = if self.moving { Running } else { Idle }
  }
  self.skinning_cache_dirty = true
}

///|
fn CharacterModel::rotate_bone(
  self : CharacterModel,
  index : Int32,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  let q = @math3d.Quaternion::from_axis_angle(@math3d.Vec3::unit_y(), y)
    .multiply(@math3d.Quaternion::from_axis_angle(@math3d.Vec3::unit_x(), x))
    .multiply(@math3d.Quaternion::from_axis_angle(@math3d.Vec3::unit_z(), z))
  self.local_poses[index] = self.local_poses[index].with_rotation(q)
}

///|
fn CharacterModel::compute_skinning(
  self : CharacterModel,
) -> Array[@math3d.Mat4] {
  if !self.skinning_cache_dirty {
    return self.cached_skinning_matrices
  }
  for i in 0..<char_num_bones {
    // Sample existing authored clips and procedural poses in their original space.
    self.local_poses[i] = reflect_hunter_pose(
      self.skeleton.bones[i].local_transform,
    )
  }
  let phase = self.time * 2.0 * @math.PI / run_anim_duration
  let stride = if self.moving { @math.sin(phase) } else { 0.0 }
  let bob = if self.moving { @math.sin(phase).abs() * 0.035 } else { 0.0 }
  self.local_poses[0] = self.local_poses[0].with_position(
    @math3d.Vec3::new(0.0, bob, 0.0),
  )
  self.rotate_bone(8, stride * 0.65, 0.0, -0.035)
  self.rotate_bone(10, -stride * 0.65, 0.0, 0.035)
  self.rotate_bone(9, @cmp.maximum(0.0, -stride) * 0.65, 0.0, 0.0)
  self.rotate_bone(11, @cmp.maximum(0.0, stride) * 0.65, 0.0, 0.0)
  self.rotate_bone(2, -stride * 0.32 - 0.15, 0.0, -0.12)
  self.rotate_bone(6, stride * 0.4 - 0.2, 0.0, 0.12)
  self.rotate_bone(
    1,
    if self.moving {
      0.10
    } else {
      @math.sin(self.time * 2.8) * 0.018
    },
    0.0,
    stride * 0.035,
  )
  self.rotate_bone(
    5,
    -0.035,
    @math.sin(self.time * 1.7) * 0.035,
    -stride * 0.045,
  )
  self.rotate_bone(12, -0.18 - stride.abs() * 0.25, 0.0, stride * 0.12)
  self.rotate_bone(13, -0.18 - stride.abs() * 0.25, 0.0, -stride * 0.12)
  self.local_poses[16] = self.local_poses[16].with_scale(@math3d.Vec3::zero())
  match self.anim_state {
    Idle => {
      // Stagger the feet and counter-rotate the shoulders. Keep the gaze on
      // the aim direction without moving either hand out of its socket.
      let breath = @math.sin(self.time * 2.8)
      self.rotate_bone(8, -0.18, -0.08, -0.103)
      self.rotate_bone(9, 0.145, 0.0, 0.093)
      self.rotate_bone(10, 0.12, 0.18, 0.109)
      self.rotate_bone(11, -0.089, 0.0, -0.101)
      self.rotate_bone(1, 0.054 + breath * 0.016, 0.214, -0.037)
      self.rotate_bone(5, -0.119, -0.194 + breath * 0.018, 0.048)
      self.rotate_bone(2, -0.17 + breath * 0.019, -0.263, 0.126)
      self.rotate_bone(6, 0.068, 0.172, -0.096)
      self.rotate_bone(3, -0.374, 0.0, -0.056)
      self.rotate_bone(7, -0.623 + breath * 0.026, 0.0, 0.093)
      if self.weapon.kind == @game.Cleaver {
        self.rotate_bone(4, 0.615, 0.44, 0.827)
      }
    }
    Whirling => self.sample_whirlwind()
    Guarding => self.sample_guard()
    Casting(kind) => self.sample_hunter_art(kind)
    Charging => self.sample_charge()
    Attacking => self.sample_weapon_attack()
    Hurt =>
      self.rotate_bone(
        1,
        -@math.sin(self.action_time / 0.24 * @math.PI) * 0.35,
        0.0,
        0.12,
      )
    Dodging => {
      let t = self.action_time / 0.24
      self.local_poses[0] = self.local_poses[0].with_position(
        @math3d.Vec3::new(0.0, -0.1 * @math.sin(t * @math.PI), 0.0),
      )
      self.rotate_bone(1, 0.7 * @math.sin(t * @math.PI), 0.0, -0.2)
      self.rotate_bone(2, -0.65, 0.0, -0.3)
      self.rotate_bone(6, 0.7, 0.0, 0.3)
      self.rotate_bone(12, -0.9, 0.0, -0.2)
      self.rotate_bone(13, -0.9, 0.0, 0.2)
    }
    _ => ()
  }
  for i in 0..<char_num_bones {
    self.local_poses[i] = reflect_hunter_pose(self.local_poses[i])
  }
  let world = self.skeleton.compute_world_transforms(self.local_poses)
  self.cached_skinning_matrices = self.skeleton.compute_skinning_matrices(world)
  self.skinning_cache_dirty = false
  self.skinning_cache_builds += 1
  self.cached_skinning_matrices
}

///|
pub extend CharAnimState with Eq::{not_equal, equal}
