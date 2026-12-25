///|
fn box_axes(rotation : @math3d.Quaternion) -> Array[@math3d.Vec3] {
  [
    rotation.rotate_vec3(@math3d.Vec3::unit_x()),
    rotation.rotate_vec3(@math3d.Vec3::unit_y()),
    rotation.rotate_vec3(@math3d.Vec3::unit_z()),
  ]
}

///|
fn box_frame(
  body : RigidBody,
) -> (@math3d.Vec3, @math3d.Vec3, @math3d.Quaternion) {
  match body.collider {
    AABBShape(half_extents=he, offset~) =>
      (body.position.add(offset), he, @math3d.Quaternion::identity())
    BoxShape(half_extents=he, offset~) =>
      (body.position.add(body.rotation.rotate_vec3(offset)), he, body.rotation)
    SphereShape(..) => abort("Expected box collider")
  }
}

///|
pub fn RigidBody::raycast(
  self : RigidBody,
  ray : @collision3d.Ray,
) -> @collision3d.HitResult {
  match self.collider {
    SphereShape(offset~, radius~) =>
      ray.intersects_sphere(
        @collision3d.Sphere::new(self.position.add(offset), radius),
      )
    AABBShape(..) => ray.intersects_aabb(self.world_aabb())
    BoxShape(..) => {
      let (center, he, rotation) = box_frame(self)
      let inverse = rotation.conjugate()
      let local_space = @collision3d.Ray::new(
        inverse.rotate_vec3(ray.origin.sub(center)),
        inverse.rotate_vec3(ray.direction),
      )
      let hit = local_space.intersects_aabb(
        @collision3d.AABB::new(he.negate(), he),
      )
      { ..hit, point: center.add(rotation.rotate_vec3(hit.point)), }
    }
  }
}

///|
pub fn RigidBody::intersects_sphere(
  self : RigidBody,
  sphere : @collision3d.Sphere,
) -> Bool {
  match self.collider {
    SphereShape(offset~, radius~) =>
      @collision3d.Sphere::new(self.position.add(offset), radius).intersects_sphere(
        sphere,
      )
    AABBShape(..) => self.world_aabb().intersects_sphere(sphere)
    BoxShape(..) => {
      let (center, he, rotation) = box_frame(self)
      let point = rotation.conjugate().rotate_vec3(sphere.center.sub(center))
      @collision3d.AABB::new(he.negate(), he).intersects_sphere(
        @collision3d.Sphere::new(point, sphere.radius),
      )
    }
  }
}

///|
fn sphere_box(
  sphere : RigidBody,
  offset : @math3d.Vec3,
  radius : Double,
  box : RigidBody,
  he : @math3d.Vec3,
  box_offset : @math3d.Vec3,
  swapped : Bool,
) -> Contact? {
  let center = box.position.add(box.rotation.rotate_vec3(box_offset))
  let local_sphere = {
    ..sphere,
    position: box.rotation
    .conjugate()
    .rotate_vec3(sphere.position.add(offset).sub(center)),
  }
  let local_box = { ..box, position: @math3d.Vec3::zero(), }
  match
    sphere_aabb(
      local_sphere,
      @math3d.Vec3::zero(),
      radius,
      local_box,
      he,
      @math3d.Vec3::zero(),
      swapped,
    ) {
    None => None
    Some(contact) =>
      Some({
        ..contact,
        normal: box.rotation.rotate_vec3(contact.normal),
        contact_point: center.add(
          box.rotation.rotate_vec3(contact.contact_point),
        ),
      })
  }
}

///|
fn box_radius(
  axes : Array[@math3d.Vec3],
  half : @math3d.Vec3,
  n : @math3d.Vec3,
) -> Double {
  axes[0].dot(n).abs() * half.x +
  axes[1].dot(n).abs() * half.y +
  axes[2].dot(n).abs() * half.z
}

///|
/// The one contact that stands for two boxes. The world takes up to four of
/// them from `ContactPoints3D` where a box can turn.
fn box_box(a : RigidBody, b : RigidBody) -> Contact? {
  let pair = BoxPair3D::new()
  pair.place(a, b)
  if pair.separate() {
    None
  } else {
    Some(pair.middle_contact(a, b))
  }
}
