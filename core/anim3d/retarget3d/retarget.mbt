///|
/// Carries clips made for one humanoid skeleton over to another. Bones are
/// matched by name, and the two may differ in rest pose (arms out or down), in
/// the axes of their bones and in proportions.
pub struct Retarget {
  source : @skeleton3d.Skeleton
  target : @skeleton3d.Skeleton
  matches : Array[Int32] // source bone per target bone, -1 without one
  turns : Array[@math3d.Quaternion] // source world rotation -> target's, in rest
  source_order : Array[Int32]
  target_order : Array[Int32]
  hips : (Int32, Int32)?
  scale : Double
}

///|
pub fn Retarget::new(
  source : @skeleton3d.Skeleton,
  target : @skeleton3d.Skeleton,
) -> Retarget {
  let by_name : Map[String, Int32] = Map([])
  for i, bone in source.bones {
    by_name[bone.name] = i
  }
  let matches = target.bones.map(bone => by_name.get(bone.name).unwrap_or(-1))
  let source_order = parents_first(source)
  let target_order = parents_first(target)
  let source_rest = world_rotations(source, source_order, rest_pose(source))
  let target_rest = world_rotations(target, target_order, rest_pose(target))
  let source_places = rest_places(source)
  let target_places = rest_places(target)
  let turns = Array::make(target.bone_count(), @math3d.Quaternion::identity())
  let aligned = turns.copy()
  for i in target_order {
    let bone = target.bones[i]
    if matches[i] < 0 || !is_limb(bone.name) {
      continue
    }
    // Swing the target's limb to where the source's points in its rest pose. A
    // limb without a next joint goes along with the one before it.
    aligned[i] = if next_joint(target, matches, i) is Some(next) {
      arc(
        target_places[next].sub(target_places[i]),
        source_places[matches[next]].sub(source_places[matches[i]]),
      )
    } else if bone.parent >= 0 {
      aligned[bone.parent]
    } else {
      aligned[i]
    }
  }
  for i, from in matches {
    if from >= 0 {
      turns[i] = source_rest[from]
        .inverse()
        .multiply(aligned[i].multiply(target_rest[i]))
    }
  }
  let hips = target.bones
    .search_by(bone => bone.name == "Hips")
    .bind(i => if matches[i] >= 0 { Some((matches[i], i)) } else { None })
  let legs = (
    leg_length(source, source_places),
    leg_length(target, target_places),
  )
  let scale = if legs is (Some(from), Some(to)) { to / from } else { 1.0 }
  { source, target, matches, turns, source_order, target_order, hips, scale, }
}

///|
/// The clip for the target skeleton, sampled `fps` times per second. Bones the
/// source does not have stay in their rest pose.
pub fn Retarget::clip(
  self : Retarget,
  clip : @animation3d.AnimationClip,
  fps~ : Double = 30.0,
) -> @animation3d.AnimationClip {
  let frames = (clip.duration * fps).ceil().to_int().max(1)
  let times = Array::makei(frames + 1, i => {
    clip.duration * i.to_double() / frames.to_double()
  })
  let rotations : Array[Array[Double]] = Array::makei(
    self.target.bone_count(),
    _ => [],
  )
  let places : Array[Double] = []
  let player = @animation3d.AnimationPlayer::new(clip)
  player.set_looping(false)
  let source_rest = rest_pose(self.source)
  let target_rest = rest_pose(self.target)
  let world = Array::make(
    self.target.bone_count(),
    @math3d.Quaternion::identity(),
  )
  let hips = self.hips.map(pair => {
    let (from, to) = pair
    let parent = self.target.bones[to].parent
    let above = if parent < 0 {
      @math3d.Mat4::identity()
    } else {
      self.target.compute_world_transforms(target_rest)[parent]
    }
    (
      from,
      rest_places(self.source)[from],
      rest_places(self.target)[to],
      above.inverse(),
    )
  })
  for time in times {
    player.set_time(time)
    let pose = source_rest.copy()
    @animation3d.apply_node_poses(pose, player.sample())
    let moved = world_rotations(self.source, self.source_order, pose)
    for i in self.target_order {
      let bone = self.target.bones[i]
      let above = if bone.parent < 0 {
        @math3d.Quaternion::identity()
      } else {
        world[bone.parent]
      }
      let from = self.matches[i]
      if from < 0 {
        world[i] = above.multiply(bone.local_transform.rotation)
        continue
      }
      world[i] = moved[from].multiply(self.turns[i])
      let turn = above.inverse().multiply(world[i]).normalize()
      push_near(rotations[i], turn)
    }
    if hips is Some((from, source_place, target_place, to_local)) {
      let at = place(self.source.compute_world_transforms(pose)[from])
      let goal = target_place.add(at.sub(source_place).scale(self.scale))
      let at = to_local.mul_vec4(@math3d.Vec4::new(goal.x, goal.y, goal.z, 1.0))
      places.append([at.x, at.y, at.z])
    }
  }
  let channels : Array[@animation3d.AnimChannel] = []
  for i, values in rotations {
    if !values.is_empty() {
      channels.push({
        node_index: i,
        target: Rotation,
        interpolation: Linear,
        times,
        values,
      })
    }
  }
  if self.hips is Some((_, i)) {
    channels.push({
      node_index: i,
      target: Translation,
      interpolation: Linear,
      times,
      values: places,
    })
  }
  { name: clip.name, channels, duration: clip.duration, }
}

///|
/// Append `q` with the sign that keeps it next to the previous key.
fn push_near(values : Array[Double], q : @math3d.Quaternion) -> Unit {
  let n = values.length()
  let far = n >= 4 &&
    values[n - 4] * q.x +
    values[n - 3] * q.y +
    values[n - 2] * q.z +
    values[n - 1] * q.w <
    0.0
  let sign = if far { -1.0 } else { 1.0 }
  values.append([q.x * sign, q.y * sign, q.z * sign, q.w * sign])
}

///|
/// Arms, legs and fingers rest in different directions from rig to rig. The
/// spine, the shoulders and the feet keep the posture of their own model.
fn is_limb(name : String) -> Bool {
  name.contains("Hand") ||
  name.has_suffix("Arm") ||
  name.has_suffix("UpLeg") ||
  name.has_suffix("Leg")
}

///|
/// The joint a limb points at, when both skeletons have it.
fn next_joint(
  skeleton : @skeleton3d.Skeleton,
  matches : Array[Int32],
  index : Int32,
) -> Int32? {
  let name = skeleton.bones[index].name
  let mut only = None
  for i, bone in skeleton.bones {
    if bone.parent == index && matches[i] >= 0 {
      // A hand has five fingers; the middle one shows where it points.
      if !name.has_suffix("Hand") || bone.name.has_suffix("Middle1") {
        only = Some(i)
        break
      }
    }
  }
  only
}

///|
fn rest_pose(
  skeleton : @skeleton3d.Skeleton,
) -> Array[@transform3d.Transform3D] {
  skeleton.bones.map(bone => bone.local_transform)
}

///|
fn place(matrix : @math3d.Mat4) -> @math3d.Vec3 {
  let at = matrix.mul_vec4(@math3d.Vec4::new(0.0, 0.0, 0.0, 1.0))
  @math3d.Vec3::new(at.x, at.y, at.z)
}

///|
fn rest_places(skeleton : @skeleton3d.Skeleton) -> Array[@math3d.Vec3] {
  skeleton.compute_world_transforms(rest_pose(skeleton)).map(place)
}

///|
/// glTF allows a joint to be listed before its parent.
fn parents_first(skeleton : @skeleton3d.Skeleton) -> Array[Int32] {
  let order : Array[Int32] = []
  let done = Array::make(skeleton.bone_count(), false)
  fn visit(i : Int32) -> Unit {
    if done[i] {
      return
    }
    done[i] = true
    if skeleton.bones[i].parent >= 0 {
      visit(skeleton.bones[i].parent)
    }
    order.push(i)
  }

  for i in 0..<skeleton.bone_count() {
    visit(i)
  }
  order
}

///|
fn world_rotations(
  skeleton : @skeleton3d.Skeleton,
  order : Array[Int32],
  pose : Array[@transform3d.Transform3D],
) -> Array[@math3d.Quaternion] {
  let world = pose.map(bone => bone.rotation)
  for i in order {
    let parent = skeleton.bones[i].parent
    if parent >= 0 {
      world[i] = world[parent].multiply(world[i])
    }
  }
  world
}

///|
/// Hip to ankle along the left leg.
fn leg_length(
  skeleton : @skeleton3d.Skeleton,
  places : Array[@math3d.Vec3],
) -> Double? {
  let joints = ["LeftUpLeg", "LeftLeg", "LeftFoot"].filter_map(name => {
    skeleton.bones.search_by(bone => bone.name == name)
  })
  guard joints is [hip, knee, ankle] else { return None }
  let length = places[knee].sub(places[hip]).length() +
    places[ankle].sub(places[knee]).length()
  if length > 0.0 {
    Some(length)
  } else {
    None
  }
}

///|
/// The shortest turn from one direction to the other.
fn arc(from : @math3d.Vec3, to : @math3d.Vec3) -> @math3d.Quaternion {
  let a = from.normalize()
  let b = to.normalize()
  let axis = a.cross(b)
  let w = 1.0 + a.dot(b)
  // Opposite directions have no shortest turn; no two rest poses are that far.
  if w < 1.0e-6 {
    @math3d.Quaternion::identity()
  } else {
    @math3d.Quaternion::new(axis.x, axis.y, axis.z, w).normalize()
  }
}
