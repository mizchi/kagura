///|
/// Clips that any human character can use, such as
/// `motions.glb` of the 3D starter. The clips named `idle`, `walk`, `run`, `jump`
/// and `action` stand in for motions a character does not have itself.
struct MotionLibrary {
  skeleton : @skeleton3d.Skeleton
  clips : Map[String, @animation3d.AnimationClip]
}

///|
pub fn MotionLibrary::from_glb(data : Bytes) -> MotionLibrary raise AvatarError {
  let (_, skeleton, clips, _) = try {
    let (source, buffers) = @gltf.parse_glb(data)
    @gltf.skinned_scene_from_gltf(source, buffers)
  } catch {
    _ => raise AvatarError("the motion library could not be read")
  }
  guard skeleton is Some(skeleton) else {
    raise AvatarError("the motion library has no bones")
  }
  let by_name : Map[String, @animation3d.AnimationClip] = Map([])
  for clip in clips {
    by_name[clip.name] = clip
  }
  { skeleton, clips: by_name, }
}

///|
pub fn MotionLibrary::names(self : MotionLibrary) -> Array[String] {
  self.clips.keys().to_array()
}

///|
/// The clips a character can play by name. Those of the library are fitted to
/// the character's skeleton when they are first used.
priv struct Repertoire {
  own : Map[String, @animation3d.AnimationClip]
  library : MotionLibrary?
  retarget : @retarget3d.Retarget?
}

///|
fn Repertoire::new(
  skeleton : @skeleton3d.Skeleton,
  clips : Array[@animation3d.AnimationClip],
  library : MotionLibrary?,
) -> Repertoire {
  let own : Map[String, @animation3d.AnimationClip] = Map([])
  for clip in clips {
    own[clip.name] = clip
  }
  {
    own,
    library,
    // Without hips in common there is no body to carry a motion over to. The
    // clips would play and nothing would move.
    retarget: library
    .map(library => @retarget3d.Retarget::new(library.skeleton, skeleton))
    .filter(retarget => retarget.hips is Some(_)),
  }
}

///|
fn Repertoire::get(
  self : Repertoire,
  name : String,
) -> @animation3d.AnimationClip? {
  if self.own.get(name) is Some(clip) {
    return Some(clip)
  }
  guard (self.library, self.retarget) is (Some(library), Some(retarget)) else {
    return None
  }
  library.clips
  .get(name)
  .map(clip => {
    let fitted = retarget.clip(clip)
    self.own[name] = fitted
    fitted
  })
}

///|
/// How fast the feet of a walk or run in place slide back, in units of the
/// model per second. The foot on the ground is the lower one.
fn stride_speed(
  skeleton : @skeleton3d.Skeleton,
  clip : @animation3d.AnimationClip,
) -> Double? {
  let feet = ["LeftToeBase", "RightToeBase"].filter_map(name => {
    bone_index(skeleton, name)
  })
  guard feet.length() == 2 && clip.duration > 0.0 else { return None }
  let steps = 60
  let player = @animation3d.AnimationPlayer::new(clip)
  let places = Array::makei(steps, i => {
    player.set_time(clip.duration * i.to_double() / steps.to_double())
    let pose = skeleton.bones.map(bone => bone.local_transform)
    @animation3d.apply_node_poses(pose, player.sample())
    let world = skeleton.compute_world_transforms(pose)
    feet.map(foot => world[foot].mul_vec4(@math3d.Vec4::new(0.0, 0.0, 0.0, 1.0)))
  })
  let floor = places.fold(init=1.0e30, (low, feet) => {
    low.min(feet[0].y).min(feet[1].y)
  })
  let top = places.fold(init=-1.0e30, (high, feet) => {
    high.max(feet[0].y).max(feet[1].y)
  })
  // Only the frames in which that foot is down count; a run also flies.
  let speeds : Array[Double] = []
  for i in 1..<steps {
    let foot = if places[i][0].y < places[i][1].y { 0 } else { 1 }
    let (before, after) = (places[i - 1][foot], places[i][foot])
    if before.y.max(after.y) - floor < (top - floor) * 0.15 {
      speeds.push((before.z - after.z) * steps.to_double() / clip.duration)
    }
  }
  guard !speeds.is_empty() else { return None }
  speeds.sort()
  let middle = speeds[speeds.length() / 2]
  if middle > 0.0 {
    Some(middle)
  } else {
    None
  }
}
