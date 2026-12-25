///|
/// Two boxes, and the direction in which they overlap least.
///
/// The working memory of the box contacts. A world keeps one and fills it again
/// for every pair of boxes, so that a pair allocates only the contacts it
/// returns.
///
/// Axes are numbered 0-2 for the face normals of `a`, 3-5 for those of `b`, and
/// 6-14 for an edge of `a` crossed with an edge of `b`.
priv struct BoxPair3D {
  mut center_a : @math3d.Vec3
  mut center_b : @math3d.Vec3
  half_a : FixedArray[Double]
  half_b : FixedArray[Double]
  /// The axes of each box, one after another.
  axes_a : FixedArray[Double]
  axes_b : FixedArray[Double]
  /// `axis i of a` dot `axis j of b`, at `i * 3 + j`.
  turn : FixedArray[Double]
  /// From `a` to `b`, along the axes of each.
  delta_a : FixedArray[Double]
  delta_b : FixedArray[Double]
  mut axis : Int32
  mut overlap : Double
  /// The face of one box that lies on a face of the other, cut to that face.
  mut outline : BoxOutline3D
  mut spare : BoxOutline3D
}

///|
/// A polygon on a face: `x` and `y` along the face, and `z` above it.
priv struct BoxOutline3D {
  x : FixedArray[Double]
  y : FixedArray[Double]
  z : FixedArray[Double]
  mut count : Int32
}

///|
fn BoxOutline3D::new() -> BoxOutline3D {
  // Four cuts leave a square with eight corners at most. Where rounding dents it,
  // a cut can add half as many as there are: 4, 6, 9, 13, 19.
  {
    x: FixedArray::make(20, 0.0),
    y: FixedArray::make(20, 0.0),
    z: FixedArray::make(20, 0.0),
    count: 0,
  }
}

///|
fn BoxOutline3D::push(
  self : BoxOutline3D,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  let i = self.count
  self.x[i] = x
  self.y[i] = y
  self.z[i] = z
  self.count = i + 1
}

///|
fn BoxPair3D::new() -> BoxPair3D {
  {
    center_a: @math3d.Vec3::zero(),
    center_b: @math3d.Vec3::zero(),
    half_a: FixedArray::make(3, 0.0),
    half_b: FixedArray::make(3, 0.0),
    axes_a: FixedArray::make(9, 0.0),
    axes_b: FixedArray::make(9, 0.0),
    turn: FixedArray::make(9, 0.0),
    delta_a: FixedArray::make(3, 0.0),
    delta_b: FixedArray::make(3, 0.0),
    axis: 0,
    overlap: 0.0,
    outline: BoxOutline3D::new(),
    spare: BoxOutline3D::new(),
  }
}

///|
/// Write the half sizes and the axes of a box, and return its center.
fn write_box(
  body : RigidBody,
  half : FixedArray[Double],
  axes : FixedArray[Double],
) -> @math3d.Vec3 {
  let (center, he, q) = box_frame(body)
  half[0] = he.x
  half[1] = he.y
  half[2] = he.z
  let (x2, y2, z2) = (q.x + q.x, q.y + q.y, q.z + q.z)
  axes[0] = 1.0 - (q.y * y2 + q.z * z2)
  axes[1] = q.x * y2 + q.w * z2
  axes[2] = q.x * z2 - q.w * y2
  axes[3] = q.x * y2 - q.w * z2
  axes[4] = 1.0 - (q.x * x2 + q.z * z2)
  axes[5] = q.y * z2 + q.w * x2
  axes[6] = q.x * z2 + q.w * y2
  axes[7] = q.y * z2 - q.w * x2
  axes[8] = 1.0 - (q.x * x2 + q.y * y2)
  center
}

///|
fn BoxPair3D::place(self : BoxPair3D, a : RigidBody, b : RigidBody) -> Unit {
  let ca = write_box(a, self.half_a, self.axes_a)
  let cb = write_box(b, self.half_b, self.axes_b)
  self.center_a = ca
  self.center_b = cb
  let (dx, dy, dz) = (cb.x - ca.x, cb.y - ca.y, cb.z - ca.z)
  let ax = self.axes_a
  let bx = self.axes_b
  for i in 0..<3 {
    let (ux, uy, uz) = (ax[i * 3], ax[i * 3 + 1], ax[i * 3 + 2])
    self.delta_a[i] = dx * ux + dy * uy + dz * uz
    self.delta_b[i] = dx * bx[i * 3] + dy * bx[i * 3 + 1] + dz * bx[i * 3 + 2]
    for j in 0..<3 {
      self.turn[i * 3 + j] = ux * bx[j * 3] +
        uy * bx[j * 3 + 1] +
        uz * bx[j * 3 + 2]
    }
  }
}

///|
/// How much less than the axes before it an axis has to overlap to be chosen.
///
/// Two faces that lie on each other overlap by the same amount, and so do the
/// edges around them. Rounding would choose between them anew every step, which
/// takes the contacts of a box at rest from one box to the other.
let box_axis_preference : Double = 0.95

///|
/// Find the axis along which the boxes overlap least, and by how much. Returns
/// true if some axis has them apart.
///
/// The six face normals and the nine crossed edges are the only axes that can
/// have two boxes apart.
fn BoxPair3D::separate(self : BoxPair3D) -> Bool {
  let ha = self.half_a
  let hb = self.half_b
  let turn = self.turn
  let mut least = 1.0e30
  for i in 0..<3 {
    let reach = ha[i] +
      hb[0] * turn[i * 3].abs() +
      hb[1] * turn[i * 3 + 1].abs() +
      hb[2] * turn[i * 3 + 2].abs()
    let overlap = reach - self.delta_a[i].abs()
    if overlap <= 0.0 {
      return true
    }
    if overlap < least {
      least = overlap
      self.axis = i
    }
  }
  for j in 0..<3 {
    let reach = hb[j] +
      ha[0] * turn[j].abs() +
      ha[1] * turn[3 + j].abs() +
      ha[2] * turn[6 + j].abs()
    let overlap = reach - self.delta_b[j].abs()
    if overlap <= 0.0 {
      return true
    }
    if overlap < least * box_axis_preference {
      least = overlap
      self.axis = 3 + j
    }
  }
  for i in 0..<3 {
    let (i1, i2) = ((i + 1) % 3, (i + 2) % 3)
    for j in 0..<3 {
      let c = turn[i * 3 + j]
      let length_sq = 1.0 - c * c
      // Edges that run the same way span no axis that the faces lack.
      if length_sq < 1.0e-12 {
        continue
      }
      let (j1, j2) = ((j + 1) % 3, (j + 2) % 3)
      let reach = ha[i1] * turn[i2 * 3 + j].abs() +
        ha[i2] * turn[i1 * 3 + j].abs() +
        hb[j1] * turn[i * 3 + j2].abs() +
        hb[j2] * turn[i * 3 + j1].abs()
      let distance = self.delta_a[i2] * turn[i1 * 3 + j] -
        self.delta_a[i1] * turn[i2 * 3 + j]
      let room = reach - distance.abs()
      if room <= 0.0 {
        return true
      }
      // If they almost do, it can still have long boxes apart, but it is no good as
      // a normal: the least turn of a box would swing it around.
      if length_sq < 1.0e-6 {
        continue
      }
      let overlap = room / length_sq.sqrt()
      if overlap < least * box_axis_preference {
        least = overlap
        self.axis = 6 + i * 3 + j
      }
    }
  }
  self.overlap = least
  false
}

///|
fn axis_of(axes : FixedArray[Double], i : Int32) -> @math3d.Vec3 {
  @math3d.Vec3::new(axes[i * 3], axes[i * 3 + 1], axes[i * 3 + 2])
}

///|
/// The chosen axis, pointing from `a` to `b`.
fn BoxPair3D::normal(self : BoxPair3D) -> @math3d.Vec3 {
  let axis = self.axis
  let n = if axis < 3 {
    axis_of(self.axes_a, axis)
  } else if axis < 6 {
    axis_of(self.axes_b, axis - 3)
  } else {
    axis_of(self.axes_a, (axis - 6) / 3)
    .cross(axis_of(self.axes_b, (axis - 6) % 3))
    .normalize()
  }
  if self.center_b.sub(self.center_a).dot(n) >= 0.0 {
    n
  } else {
    n.negate()
  }
}

///|
/// One contact for the whole pair: on the larger box, next to the center of the
/// smaller one, so that a small box on a large slab gets no remote contact arm.
fn BoxPair3D::middle_contact(
  self : BoxPair3D,
  a : RigidBody,
  b : RigidBody,
) -> Contact {
  let ha = self.half_a
  let hb = self.half_b
  let on_a = ha[0] * ha[0] + ha[1] * ha[1] + ha[2] * ha[2] >
    hb[0] * hb[0] + hb[1] * hb[1] + hb[2] * hb[2]
  let (center, half, axes) = if on_a {
    (self.center_a, ha, self.axes_a)
  } else {
    (self.center_b, hb, self.axes_b)
  }
  let mut contact_point = center
  for i in 0..<3 {
    let across = if on_a { self.delta_a[i] } else { -self.delta_b[i] }
    contact_point = contact_point.add(
      axis_of(axes, i).scale(across.max(-half[i]).min(half[i])),
    )
  }
  {
    body_a_id: a.id,
    body_b_id: b.id,
    normal: self.normal(),
    penetration: self.overlap,
    contact_point,
  }
}

///|
/// Two edges that cross touch at one point, between the nearest points of the
/// two.
fn BoxPair3D::edge_contact(
  self : BoxPair3D,
  a : RigidBody,
  b : RigidBody,
) -> Contact {
  let normal = self.normal()
  let i = (self.axis - 6) / 3
  let j = (self.axis - 6) % 3
  let mut on_a = self.center_a
  let mut on_b = self.center_b
  for k in 0..<3 {
    if k != i {
      let axis = axis_of(self.axes_a, k)
      let half = self.half_a[k]
      on_a = on_a.add(
        axis.scale(if axis.dot(normal) >= 0.0 { half } else { -half }),
      )
    }
    if k != j {
      let axis = axis_of(self.axes_b, k)
      let half = self.half_b[k]
      on_b = on_b.add(
        axis.scale(if axis.dot(normal) >= 0.0 { -half } else { half }),
      )
    }
  }
  let (u, v) = (axis_of(self.axes_a, i), axis_of(self.axes_b, j))
  let c = u.dot(v)
  let between = on_b.sub(on_a)
  let (du, dv) = (between.dot(u), between.dot(v))
  let (la, lb) = (self.half_a[i], self.half_b[j])
  // The nearest point of `a`, then the nearest of `b` to that one, and back:
  // edges that run almost the same way can be nearest far beyond their ends.
  let along = ((du - c * dv) / (1.0 - c * c)).max(-la).min(la)
  let along_b = (c * along - dv).max(-lb).min(lb)
  let along_a = (c * along_b + du).max(-la).min(la)
  on_a = on_a.add(u.scale(along_a))
  on_b = on_b.add(v.scale(along_b))
  {
    body_a_id: a.id,
    body_b_id: b.id,
    normal,
    penetration: self.overlap,
    contact_point: on_a.add(on_b).scale(0.5),
  }
}

///|
/// Two faces touch at the corners of their common area. Those that are above the
/// face of the chosen axis do not touch.
fn BoxPair3D::face_contacts(
  self : BoxPair3D,
  a : RigidBody,
  b : RigidBody,
  contacts : Array[Contact],
) -> Unit {
  let on_a = self.axis < 3
  let k = self.axis % 3
  let (center, half, axes, other_half) = if on_a {
    (self.center_a, self.half_a, self.axes_a, self.half_b)
  } else {
    (self.center_b, self.half_b, self.axes_b, self.half_a)
  }
  // Axis i of the box with the chosen face, dot axis j of the other box.
  let turn = (i : Int32, j : Int32) => {
    self.turn[if on_a { i * 3 + j } else { j * 3 + i }]
  }
  // The center of the other box along axis i.
  let across = (i : Int32) => {
    if on_a {
      self.delta_a[i]
    } else {
      -self.delta_b[i]
    }
  }
  let normal = self.normal()
  let outward = if on_a { normal } else { normal.negate() }
  let up = if axis_of(axes, k).dot(outward) > 0.0 { 1.0 } else { -1.0 }
  // The face of the other box that looks against the chosen one most.
  let mut m = 0
  for j in 1..<3 {
    if turn(k, j).abs() > turn(k, m).abs() {
      m = j
    }
  }
  let (u, v) = ((k + 1) % 3, (k + 2) % 3)
  let (p, q) = ((m + 1) % 3, (m + 2) % 3)
  let (hp, hq) = (other_half[p], other_half[q])
  let hm = if turn(k, m) * up < 0.0 { other_half[m] } else { -other_half[m] }
  self.outline.count = 0
  for corner in 0..<4 {
    let sp = if corner == 0 || corner == 3 { hp } else { -hp }
    let sq = if corner < 2 { hq } else { -hq }
    let along = (i : Int32) => {
      across(i) + turn(i, m) * hm + turn(i, p) * sp + turn(i, q) * sq
    }
    self.outline.push(along(u), along(v), along(k) * up - half[k])
  }
  self.cut(1.0, 0.0, half[u])
  self.cut(0.0, 1.0, half[v])
  self.cut(-1.0, 0.0, half[u])
  self.cut(0.0, -1.0, half[v])
  self.keep_below()
  let outline = self.outline
  for i in 0..<outline.count {
    // Halfway between the corner and the face.
    let height = half[k] + outline.z[i] * 0.5
    contacts.push({
      body_a_id: a.id,
      body_b_id: b.id,
      normal,
      penetration: -outline.z[i],
      contact_point: center
      .add(axis_of(axes, u).scale(outline.x[i]))
      .add(axis_of(axes, v).scale(outline.y[i]))
      .add(outward.scale(height)),
    })
  }
}

///|
/// Keep the part of the outline where `x * nx + y * ny <= limit`.
fn BoxPair3D::cut(
  self : BoxPair3D,
  nx : Double,
  ny : Double,
  limit : Double,
) -> Unit {
  let from = self.outline
  let to = self.spare
  let count = from.count
  to.count = 0
  for i in 0..<count {
    let next = if i + 1 == count { 0 } else { i + 1 }
    let (x, y, z) = (from.x[i], from.y[i], from.z[i])
    let room = limit - (x * nx + y * ny)
    let next_room = limit - (from.x[next] * nx + from.y[next] * ny)
    if room >= 0.0 {
      to.push(x, y, z)
    }
    if (room >= 0.0) != (next_room >= 0.0) {
      let t = room / (room - next_room)
      to.push(
        x + (from.x[next] - x) * t,
        y + (from.y[next] - y) * t,
        z + (from.z[next] - z) * t,
      )
    }
  }
  self.outline = to
  self.spare = from
}

///|
/// Leave the corners of the outline that are below the face, four at most: more
/// would hold the box no better and cost a constraint each.
fn BoxPair3D::keep_below(self : BoxPair3D) -> Unit {
  let from = self.outline
  let mut count = 0
  for i in 0..<from.count {
    if from.z[i] < 0.0 {
      from.x[count] = from.x[i]
      from.y[count] = from.y[i]
      from.z[count] = from.z[i]
      count += 1
    }
  }
  from.count = count
  if count <= 4 {
    return
  }
  let to = self.spare
  to.count = 0
  for i in from.widest() {
    to.push(from.x[i], from.y[i], from.z[i])
  }
  self.outline = to
  self.spare = from
}

///|
/// Twice the area of the triangle of three corners, negative if they turn
/// clockwise.
fn BoxOutline3D::area(
  self : BoxOutline3D,
  i : Int32,
  j : Int32,
  k : Int32,
) -> Double {
  let (x, y) = (self.x[i], self.y[i])
  (self.x[j] - x) * (self.y[k] - y) - (self.y[j] - y) * (self.x[k] - x)
}

///|
/// The deepest corner, the one farthest from it, and the two that with them
/// span the widest area, in the order in which they lie around it. Stacks stood
/// better when the solver took neighbours one after the other than with opposite
/// corners first.
fn BoxOutline3D::widest(self : BoxOutline3D) -> Array[Int32] {
  let pick = (score : (Int32) -> Double) => {
    let mut best = 0
    for i in 1..<self.count {
      if score(i) > score(best) {
        best = i
      }
    }
    best
  }
  let first = pick(i => -self.z[i])
  let farthest = pick(i => {
    let (dx, dy) = (self.x[i] - self.x[first], self.y[i] - self.y[first])
    dx * dx + dy * dy
  })
  let one = pick(i => self.area(first, farthest, i).abs())
  // The last lies outside the triangle of the others, as far as possible.
  let side = if self.area(first, farthest, one) >= 0.0 { -1.0 } else { 1.0 }
  let other = pick(i => {
    (self.area(first, farthest, i) * side)
    .max(self.area(farthest, one, i) * side)
    .max(self.area(one, first, i) * side)
  })
  [first, one, farthest, other]
}
