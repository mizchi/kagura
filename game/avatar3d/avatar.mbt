///|
/// Seconds a new motion takes to replace the previous one.
let blend_seconds : Double = 0.16

///|
/// Leaving the ground for less than this is a bump, not a jump.
let jump_delay : Double = 0.08

///|
/// What happens at the end of a motion started with `play`.
pub(all) enum Playback {
  Once // back to standing, walking and so on
  Hold // stay in the last pose until `stop`
  Loop // repeat until `stop`
}

///|
/// A model that plays a part: a character with bones, which picks its motion from
/// how it moves, or a thing without, such as a chest whose lid is a node of its
/// own. Physics stays with the game, which passes the velocity in. The mesh is
/// posed on the CPU, so the bone count has no shader limit.
struct Avatar {
  skeleton : @skeleton3d.Skeleton
  parts : Array[Part]
  clips : Map[Motion, @animation3d.AnimationClip]
  paces : Map[Motion, Double]
  repertoire : Repertoire
  upper : Array[Bool]
  height : Double
  scale : Double
  origin : @math3d.Vec3
  root : Int32
  head : Double // share of the height
  stand_in : Bool
  needs_idle : Bool // to stand still takes a motion, as someone who breathes
  missing : Array[String]
  apex : Double?
  mut player : @animation3d.AnimationPlayer?
  mut motion : Motion
  mut previous : Array[@transform3d.Transform3D]
  mut pose : Array[@transform3d.Transform3D]
  mut blend : Double
  mut played : (String, Playback)?
  mut action : @animation3d.AnimationPlayer?
  mut air_time : Double
  mut heading : Double
  mut shown : Array[@transform3d.Transform3D] // the pose the meshes have now
  mut revision : Int32
}

///|
/// The meshes of one material.
priv struct Part {
  asset : @scene3d.SkinnedMeshAsset
  material : @scene3d.Material
}

///|
/// `image_id` is the source image the platform decodes the texture into. `library`
/// provides the motions the model does not have, and `color` paints the model.
/// Without a skin, each node of the model is a bone, so that its own clips move
/// it all the same.
pub fn Avatar::from_glb(
  data : Bytes,
  spec : AvatarSpec,
  image_id~ : Int32 = -1,
  library? : MotionLibrary,
  color? : @math3d.Vec4,
) -> Avatar raise AvatarError {
  let { skeleton, clips, parts, skinned, } = try {
    let (source, buffers) = @gltf.parse_glb(data)
    @gltf.jointed_model_from_gltf(source, buffers)
  } catch {
    _ => raise AvatarError("\{spec.id}: the model could not be read")
  }
  guard !parts.is_empty() else {
    raise AvatarError("\{spec.id}: the model has no mesh")
  }
  if !skinned {
    // A thing may be modelled anywhere in its scene. With the scene moved, its
    // node in the game is where it stands, like that of the block before it.
    let (low, high) = resting_corners(
      skeleton,
      parts.map(part => @scene3d.SkinnedMeshAsset::new(part.mesh, part.skin)),
    )
    let middle = low.lerp(high, 0.5)
    skeleton.bones[0] = {
      ..skeleton.bones[0],
      local_transform: @transform3d.Transform3D::from_position(
        @math3d.Vec3::new(-middle.x, -low.y, -middle.z),
      ),
    }
  }
  let repertoire = Repertoire::new(skeleton, clips, library)
  let motions = winged_motions(skeleton)
  for motion, name in spec.motions {
    guard repertoire.get(name) is Some(clip) else {
      raise AvatarError("\{spec.id}: the model has no motion \{name}")
    }
    motions[motion] = clip
  }
  let paces = spec.paces.copy()
  for motion in ([Idle, Walk, Run, Jump, Action] : Array[Motion]) {
    if !motions.contains(motion) && repertoire.get(motion.name()) is Some(clip) {
      motions[motion] = clip
    }
  }
  Avatar::new(
    skeleton,
    parts.map(part => {
      asset: @scene3d.SkinnedMeshAsset::new(part.mesh, part.skin),
      material: @scene3d.Material::new(
        color=color.unwrap_or(part.color),
        src_image_id=if part.textured { image_id } else { -1 },
      ),
    }),
    motions,
    height=spec.height,
    paces~,
    repertoire~,
    stand_in=spec.stand_in,
    needs_idle=skinned,
  )
}

///|
fn Avatar::new(
  skeleton : @skeleton3d.Skeleton,
  parts : Array[Part],
  clips : Map[Motion, @animation3d.AnimationClip],
  height~ : Double,
  paces~ : Map[Motion, Double] = Map([]),
  repertoire~ : Repertoire = Repertoire::new(skeleton, [], None),
  stand_in~ : Bool = false,
  needs_idle~ : Bool = true,
) -> Avatar raise AvatarError {
  let rest = skeleton.bones.map(bone => bone.local_transform)
  let (low, high) = resting_corners(skeleton, parts.map(part => part.asset))
  let extent = high.y - low.y
  guard extent > 0.0 else { raise AvatarError("the model has no height") }
  let paces = paces.copy()
  for motion in ([Walk, Run] : Array[Motion]) {
    // A clip of the library runs at its own speed, which depends on the legs.
    if !paces.contains(motion) &&
      clips.get(motion) is Some(clip) &&
      clip.name == motion.name() &&
      stride_speed(skeleton, clip) is Some(speed) {
      paces[motion] = speed / extent
    }
  }
  let winged = is_winged(skeleton)
  let waist = if winged { "Neck" } else { "Spine" }
  let root = bone_index(skeleton, "Hips").unwrap_or(0)
  let avatar = {
    skeleton,
    parts,
    clips,
    paces,
    repertoire,
    // A body without a waist acts with all of it.
    upper: if bone_index(skeleton, waist) is None {
      Array::make(skeleton.bone_count(), true)
    } else {
      bones_below(skeleton, waist)
    },
    height,
    scale: height / extent,
    origin: @math3d.Vec3::new(
      (low.x + high.x) / 2.0,
      low.y,
      (low.z + high.z) / 2.0,
    ),
    root,
    head: match bone_index(skeleton, "Head") {
      Some(head) => (joint_height(skeleton, rest, head) - low.y) / extent
      None => 0.85
    },
    stand_in,
    needs_idle,
    missing: [],
    // Wings keep beating in the air; a recorded jump has one highest point.
    apex: if winged {
      None
    } else {
      clips.get(Jump).bind(clip => highest_moment(skeleton, clip, root))
    },
    player: None,
    motion: Idle,
    previous: rest,
    pose: rest,
    blend: 1.0,
    played: None,
    action: None,
    air_time: 0.0,
    heading: 0.0,
    shown: [],
    revision: 0,
  }
  avatar.enter(Idle)
  avatar.blend = 1.0
  avatar.apply()
  avatar
}

///|
/// Another character with the same body, in its own pose. Loading the model once
/// and calling this for each further character saves the work of reading it.
pub fn Avatar::variant(
  self : Avatar,
  height~ : Double = self.height,
  color? : @math3d.Vec4,
) -> Avatar {
  let rest = self.skeleton.bones.map(bone => bone.local_transform)
  let avatar = {
    ..self,
    parts: self.parts.map(part => {
      asset: @scene3d.SkinnedMeshAsset::new(
        part.asset.bind_mesh,
        part.asset.skin_data,
      ),
      material: {
        ..part.material,
        color: color.unwrap_or(part.material.color),
      },
    }),
    height,
    scale: self.scale * height / self.height,
    missing: [],
    player: None,
    previous: rest,
    pose: rest,
    played: None,
    action: None,
    air_time: 0.0,
    heading: 0.0,
    shown: [],
    revision: 0,
  }
  avatar.enter(Idle)
  avatar.blend = 1.0
  avatar.apply()
  avatar
}

///|
fn skinning(
  skeleton : @skeleton3d.Skeleton,
  pose : Array[@transform3d.Transform3D],
) -> Array[@math3d.Mat4] {
  skeleton.compute_skinning_matrices(skeleton.compute_world_transforms(pose))
}

///|
/// The lowest and the highest corner of the box around a model at rest. The
/// joints place its meshes, so they are measured in that pose.
fn resting_corners(
  skeleton : @skeleton3d.Skeleton,
  assets : Array[@scene3d.SkinnedMeshAsset],
) -> (@math3d.Vec3, @math3d.Vec3) {
  let rest = skinning(
    skeleton,
    skeleton.bones.map(bone => bone.local_transform),
  )
  let mut low = @math3d.Vec3::one().scale(1.0e30)
  let mut high = low.negate()
  for asset in assets {
    let box = asset.skinned_mesh(0, rest).bounds()
    low = @math3d.Vec3::new(
      low.x.min(box.min_x),
      low.y.min(box.min_y),
      low.z.min(box.min_z),
    )
    high = @math3d.Vec3::new(
      high.x.max(box.max_x),
      high.y.max(box.max_y),
      high.z.max(box.max_z),
    )
  }
  (low, high)
}

///|
/// Marks the named bone and everything attached to it.
fn bones_below(skeleton : @skeleton3d.Skeleton, name : String) -> Array[Bool] {
  Array::makei(skeleton.bone_count(), i => {
    let mut at = i
    while at >= 0 && skeleton.bones[at].name != name {
      at = skeleton.bones[at].parent
    }
    at >= 0
  })
}

///|
fn joint_height(
  skeleton : @skeleton3d.Skeleton,
  pose : Array[@transform3d.Transform3D],
  joint : Int32,
) -> Double {
  skeleton.compute_world_transforms(pose)[joint].mul_vec4(
    @math3d.Vec4::new(0.0, 0.0, 0.0, 1.0),
  ).y
}

///|
fn highest_moment(
  skeleton : @skeleton3d.Skeleton,
  clip : @animation3d.AnimationClip,
  root : Int32,
) -> Double? {
  let player = @animation3d.AnimationPlayer::new(clip)
  let mut best = 0.0
  let mut top = -1.0e30
  let mut low = 1.0e30
  for i in 0..<40 {
    let time = clip.duration * i.to_double() / 40.0
    player.set_time(time)
    let pose = skeleton.bones.map(bone => bone.local_transform)
    @animation3d.apply_node_poses(pose, player.sample())
    let height = joint_height(skeleton, pose, root)
    low = low.min(height)
    if height > top {
      top = height
      best = time
    }
  }
  // A jump recorded on the spot has no top to hold, so it just plays.
  if top - low > top.abs() * 0.01 {
    Some(best)
  } else {
    None
  }
}

///|
pub fn Avatar::motion(self : Avatar) -> Motion {
  self.motion
}

///|
pub fn Avatar::height(self : Avatar) -> Double {
  self.height
}

///|
/// How high the head is above the feet while standing. A camera that aims there
/// still finds the face after another model took over.
pub fn Avatar::head(self : Avatar) -> Double {
  self.height * self.head
}

///|
/// A block, or a model whose entry in the character list says `stand_in`.
pub fn Avatar::is_stand_in(self : Avatar) -> Bool {
  self.stand_in
}

///|
/// Motions the game asked for that this character does not have, each once. For
/// a stand-in this is what the finished model has to bring.
pub fn Avatar::missing(self : Avatar) -> Array[String] {
  self.missing.copy()
}

///|
fn Avatar::clip(self : Avatar, name : String) -> @animation3d.AnimationClip? {
  self.noted(name, self.repertoire.get(name))
}

///|
fn Avatar::clip_of(
  self : Avatar,
  motion : Motion,
) -> @animation3d.AnimationClip? {
  self.noted(motion.name(), self.clips.get(motion))
}

///|
fn Avatar::noted(
  self : Avatar,
  name : String,
  clip : @animation3d.AnimationClip?,
) -> @animation3d.AnimationClip? {
  if clip is None && !self.missing.contains(name) {
    self.missing.push(name)
  }
  clip
}

///|
/// Radians around +Y; 0 faces +Z.
pub fn Avatar::heading(self : Avatar) -> Double {
  self.heading
}

///|
/// Where it looks, as a direction of length 1.
pub fn Avatar::facing(self : Avatar) -> @math3d.Vec3 {
  @math3d.Vec3::new(@math.sin(self.heading), 0.0, @math.cos(self.heading))
}

///|
pub fn Avatar::is_acting(self : Avatar) -> Bool {
  self.action is Some(_)
}

///|
/// Turn to the horizontal part of `direction` at once.
pub fn Avatar::face(self : Avatar, direction : @math3d.Vec3) -> Unit {
  if direction.x * direction.x + direction.z * direction.z > 1.0e-6 {
    self.heading = @math.atan2(direction.x, direction.z)
  }
}

///|
/// Face `direction` and play the action over the current motion. `motion` is the
/// name of another clip to use for it.
pub fn Avatar::act(
  self : Avatar,
  direction : @math3d.Vec3,
  motion? : String,
) -> Unit {
  self.face(direction)
  let clip = match motion {
    Some(name) => self.clip(name)
    None => self.clip_of(Action)
  }
  if clip is Some(clip) {
    let player = @animation3d.AnimationPlayer::new(clip)
    player.set_looping(false)
    self.action = Some(player)
  }
}

///|
/// Play a clip with the whole body instead of standing, walking or jumping. The
/// game decides whether the character may move meanwhile. Returns false when
/// neither the model nor the library has the clip; `missing` then lists it.
pub fn Avatar::play(
  self : Avatar,
  name : String,
  playback~ : Playback = Once,
) -> Bool {
  guard self.clip(name) is Some(clip) else { return false }
  let player = @animation3d.AnimationPlayer::new(clip)
  player.set_looping(playback is Loop)
  self.played = Some((name, playback))
  self.action = None
  self.start(Some(player))
  true
}

///|
/// The clip started with `play` that is still showing.
pub fn Avatar::playing(self : Avatar) -> String? {
  self.played.map(played => played.0)
}

///|
/// Go back from `play` to standing, walking and so on.
pub fn Avatar::stop(self : Avatar) -> Unit {
  if self.played is Some(_) {
    self.enter(self.motion)
  }
}

///|
/// Blend from the pose on screen into a new motion.
fn Avatar::start(self : Avatar, player : @animation3d.AnimationPlayer?) -> Unit {
  self.previous = self.pose
  self.blend = 0.0
  self.player = player
}

///|
fn Avatar::enter(self : Avatar, motion : Motion) -> Unit {
  self.motion = motion
  self.played = None
  let own = if motion is Idle && !self.needs_idle {
    self.clips.get(Idle)
  } else {
    self.clip_of(motion)
  }
  self.start(
    match own {
      Some(clip) => Some(@animation3d.AnimationPlayer::new(clip))
      // A model without this motion keeps standing.
      None => self.clips.get(Idle).map(@animation3d.AnimationPlayer::new)
    },
  )
  if motion is Jump && self.apex is Some(apex) && self.player is Some(player) {
    player.set_time((apex - 0.2).max(0.0))
  }
}

///|
/// Speeds, in body heights per second, at which the stock motions look right.
fn natural_speed(motion : Motion) -> Double? {
  match motion {
    Walk => Some(0.85)
    Run => Some(2.8)
    _ => None
  }
}

///|
/// Advance by `dt` seconds. `velocity` is in units per second; only its
/// horizontal part turns the character and chooses between standing and running.
pub fn Avatar::update(
  self : Avatar,
  dt : Double,
  velocity~ : @math3d.Vec3,
  grounded~ : Bool,
) -> Unit {
  let speed = (velocity.x * velocity.x + velocity.z * velocity.z).sqrt()
  let pace = speed / self.height
  self.air_time = if grounded { 0.0 } else { self.air_time + dt }
  let next = if self.air_time > jump_delay {
    Jump
  } else if pace > (if self.motion is Run { 1.3 } else { 1.6 }) {
    Run
  } else if pace > (if self.motion is Walk { 0.12 } else { 0.2 }) {
    Walk
  } else {
    Idle
  }
  if self.played is Some(_) {
    // Shown again when the played clip ends.
    self.motion = next
  } else if next != self.motion {
    self.enter(next)
  }
  if self.played is Some((_, playback)) && self.player is Some(player) {
    player.update(dt)
    if playback is Once &&
      player.current_time() >= player.clip.duration - 1.0e-6 {
      self.enter(next)
    }
  } else if self.player is Some(player) {
    let recorded = self.paces.get(self.motion)
    if (if recorded is None { natural_speed(self.motion) } else { recorded })
      is Some(natural) {
      player.set_speed((pace / natural).clamp(min=0.6, max=1.6))
    }
    player.update(dt)
    // Hold the top of the jump for as long as the fall takes.
    if self.motion is Jump &&
      self.apex is Some(apex) &&
      player.current_time() > apex {
      player.set_time(apex)
    }
  }
  self.blend = (self.blend + dt / blend_seconds).min(1.0)
  if self.action is Some(player) {
    player.update(dt)
    if player.current_time() >= player.clip.duration - 1.0e-6 {
      self.action = None
    }
  } else if speed > 0.3 {
    self.turn_towards(@math.atan2(velocity.x, velocity.z), dt)
  }
  self.apply()
}

///|
fn Avatar::turn_towards(self : Avatar, target : Double, dt : Double) -> Unit {
  let turn = 2.0 * @math.PI
  let mut difference = target - self.heading
  while difference > @math.PI {
    difference -= turn
  }
  while difference < -@math.PI {
    difference += turn
  }
  self.heading += difference * (dt * 12.0).min(1.0)
}

///|
/// How much of the action shows: quick in, slower out.
fn action_weight(time : Double, duration : Double) -> Double {
  (time / 0.08).min((duration - time) / 0.2).clamp(min=0.0, max=1.0)
}

///|
fn Avatar::apply(self : Avatar) -> Unit {
  let rest = self.skeleton.bones.map(bone => bone.local_transform)
  let mut pose = rest.copy()
  if self.player is Some(player) {
    @animation3d.apply_node_poses(pose, player.sample())
  }
  if self.motion is Jump && self.played is None {
    // The game moves the body up; the clip must not do it a second time.
    pose[self.root] = pose[self.root].with_position(rest[self.root].position)
  }
  if self.blend < 1.0 {
    pose = @animation3d.blend_poses(self.previous, pose, self.blend)
  }
  self.pose = pose
  let shown = pose.copy()
  if self.action is Some(player) {
    let acting = rest.copy()
    @animation3d.apply_node_poses(acting, player.sample())
    let mixed = @animation3d.blend_poses(
      pose,
      acting,
      action_weight(player.current_time(), player.clip.duration),
    )
    // The legs keep walking while the upper body acts.
    for i, upper in self.upper {
      if upper {
        shown[i] = mixed[i]
      }
    }
  }
  // Most things stand still most of the time, and moving their vertices is all
  // that costs time here.
  if same_pose(shown, self.shown) {
    return
  }
  self.shown = shown
  self.revision += 1
  let matrices = skinning(self.skeleton, shown)
  for part in self.parts {
    ignore(part.asset.skinned_mesh(self.revision, matrices))
  }
}

///|
fn same_pose(
  a : Array[@transform3d.Transform3D],
  b : Array[@transform3d.Transform3D],
) -> Bool {
  a.length() == b.length() &&
  a
  .iter()
  .zip(b.iter())
  .all(pair => {
    let (a, b) = pair
    a.position == b.position && a.rotation == b.rotation && a.scale == b.scale
  })
}

///|
/// Draw the character standing on `position`.
pub fn Avatar::view(
  self : Avatar,
  key~ : String,
  position~ : @math3d.Vec3,
) -> @scene3d.View {
  let rotation = @math3d.Quaternion::from_axis_angle(axis_y, self.heading)
  // The pose of this revision is cached, so no matrices are needed.
  let mesh = (part : Part) => part.asset.skinned_mesh(self.revision, [])
  let first = self.parts[0]
  @scene3d.mesh(
    key~,
    mesh=mesh(first),
    position=position.sub(rotation.rotate_vec3(self.origin.scale(self.scale))),
    rotation~,
    scale=@math3d.Vec3::one().scale(self.scale),
    color=first.material.color,
    material=Some(first.material),
    children=Array::makei(self.parts.length() - 1, i => {
      let part = self.parts[i + 1]
      @scene3d.mesh(
        key="part\{i + 2}",
        mesh=mesh(part),
        color=part.material.color,
        material=Some(part.material),
      )
    }),
  )
}
