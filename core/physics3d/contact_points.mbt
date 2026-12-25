///|
/// The contacts of one pair of bodies.
///
/// One is enough for a ball, and for a box that cannot turn. A box that can
/// needs the corners of the face it lies on: held at one point below its center
/// it has nothing to stand on, so friction tips it over and it comes to rest on
/// an edge.
struct ContactPoints3D {
  contacts : Array[Contact]
  boxes : BoxPair3D
}

///|
pub fn ContactPoints3D::new() -> ContactPoints3D {
  { contacts: [], boxes: BoxPair3D::new(), }
}

///|
/// Replace the contacts with those of this pair: none, one, or up to four
/// between two boxes.
fn ContactPoints3D::fill(
  self : ContactPoints3D,
  a : RigidBody,
  b : RigidBody,
) -> Unit {
  self.contacts.clear()
  let turns = a.inv_inertia > 0.0 || b.inv_inertia > 0.0
  if !turns || a.collider is SphereShape(..) || b.collider is SphereShape(..) {
    if generate_contact(a, b) is Some(contact) {
      self.contacts.push(contact)
    }
    return
  }
  let boxes = self.boxes
  boxes.place(a, b)
  if boxes.separate() {
    return
  }
  if boxes.axis < 6 {
    boxes.face_contacts(a, b, self.contacts)
  } else {
    self.contacts.push(boxes.edge_contact(a, b))
  }
}
