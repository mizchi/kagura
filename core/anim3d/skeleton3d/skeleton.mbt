///|
pub fn Skeleton::new(
  bones : Array[Bone],
  inverse_bind_matrices : Array[@math3d.Mat4],
) -> Skeleton {
  { bones, inverse_bind_matrices, }
}

///|
/// A skeleton at rest: the mesh was made around the bones where their local
/// transforms put them, so the inverse bind matrices follow from the bones.
pub fn Skeleton::from_rest_pose(bones : Array[Bone]) -> Skeleton {
  let rest = Skeleton::new(bones, [])
  let world = rest.compute_world_transforms(
    bones.map(bone => bone.local_transform),
  )
  Skeleton::new(bones, world.map(matrix => matrix.inverse()))
}

///|
pub fn Skeleton::bone_count(self : Skeleton) -> Int32 {
  self.bones.length()
}

///|
/// Compute world transforms from local poses, propagating parent-to-child.
/// `local_poses` should have one Transform3D per bone.
pub fn Skeleton::compute_world_transforms(
  self : Skeleton,
  local_poses : Array[@transform3d.Transform3D],
) -> Array[@math3d.Mat4] {
  let count = self.bones.length()
  let world : Array[@math3d.Mat4] = Array::make(count, @math3d.Mat4::identity())
  for i in 0..<count {
    if self.bones[i].parent > i {
      return self.compute_unordered_world_transforms(local_poses)
    }
  }
  for i in 0..<count {
    let local_mat = local_poses[i].to_mat4()
    let parent = self.bones[i].parent
    if parent < 0 {
      world[i] = local_mat
    } else {
      world[i] = world[parent].multiply(local_mat)
    }
  }
  world
}

///|
/// glTF allows a joint to be listed before its parent.
fn Skeleton::compute_unordered_world_transforms(
  self : Skeleton,
  local_poses : Array[@transform3d.Transform3D],
) -> Array[@math3d.Mat4] {
  let world : Array[@math3d.Mat4?] = Array::make(self.bones.length(), None)
  fn resolve(i : Int32) -> @math3d.Mat4 {
    if world[i] is Some(done) {
      return done
    }
    let local_mat = local_poses[i].to_mat4()
    let parent = self.bones[i].parent
    let result = if parent < 0 {
      local_mat
    } else {
      resolve(parent).multiply(local_mat)
    }
    world[i] = Some(result)
    result
  }
  Array::makei(self.bones.length(), resolve)
}

///|
/// Compute skinning matrices: world_transform[i] * inverse_bind_matrix[i].
pub fn Skeleton::compute_skinning_matrices(
  self : Skeleton,
  world_transforms : Array[@math3d.Mat4],
) -> Array[@math3d.Mat4] {
  let count = self.bones.length()
  let result : Array[@math3d.Mat4] = Array::make(
    count,
    @math3d.Mat4::identity(),
  )
  for i in 0..<count {
    result[i] = world_transforms[i].multiply(self.inverse_bind_matrices[i])
  }
  result
}
