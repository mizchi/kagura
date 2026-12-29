///|
fn xy(v : @vector.Vec2) -> Array[Double] {
  [v.x, v.y]
}

///|
fn xyz(v : @math3d.Vec3) -> Array[Double] {
  [v.x, v.y, v.z]
}

///|
fn quat(q : @math3d.Quaternion) -> Array[Double] {
  [q.x, q.y, q.z, q.w]
}

///|
fn polygon(points : Array[@vector.Vec2]) -> Unit {
  let probes = Array::makei(256, i => {
    @vector.Vec2::new((i % 16).to_double() + 0.5, (i / 16).to_double() + 0.5)
  })
  let inside = probes.map(p => @vector.polygon_contains(points, p))
  let crossings = []
  for i in 3..<points.length() {
    let p = @vector.segment_intersection(
      points[i - 3],
      points[i - 2],
      points[i - 1],
      points[i],
    )
    crossings.push(p.map(xy).unwrap_or([]))
  }
  example("polygon", [Json(points.map(xy)), Json(probes.map(xy))], [
    Json(@vector.polygon_area(points)),
    Json(@vector.triangulate(points)),
    Json(inside),
    Json(crossings),
  ])
}

///|
fn hit(h : @collision3d.HitResult) -> Array[Double] {
  if h.hit {
    [h.distance, ..xyz(h.point)]
  } else {
    []
  }
}

///|
fn sweeps(
  a : @math3d.Vec3,
  v : @math3d.Vec3,
  r : Double,
  b : @math3d.Vec3,
  u : @math3d.Vec3,
  s : Double,
) -> Unit {
  let ext = @math3d.Vec3::new(s, s, s)
  let box = @collision3d.AABB::from_center_extents(b, ext)
  let ray = @collision3d.Ray::new(a, v)
  let plane = (p : @math3d.Vec3) => @vector.Vec2::new(p.x, p.y)
  example(
    "sweep",
    [
      Json(xyz(a)),
      Json(xyz(v)),
      Json(r),
      Json(xyz(b)),
      Json(xyz(u)),
      Json(s),
      Json(xyz(box.min)),
      Json(xyz(box.max)),
    ],
    [
      Json(
        @physics2d.sweep_circle_circle(
          plane(a),
          plane(v),
          r,
          plane(b),
          plane(u),
          s,
        ),
      ),
      Json(
        @physics2d.sweep_circle_aabb(
          plane(a),
          plane(v),
          r,
          plane(box.min),
          plane(box.max),
        ),
      ),
      Json(@physics3d.sweep_sphere_sphere(a, v, r, b, u, s)),
      Json(@physics3d.sweep_sphere_aabb(a, v, r, box.min, box.max)),
      Json(hit(ray.intersects_aabb(box))),
      Json(hit(ray.intersects_sphere(@collision3d.Sphere::new(b, s)))),
    ],
  )
}

///|
fn geometry() -> Unit {
  let v = @vector.Vec2::new
  polygon([])
  polygon([v(1.0, 1.0), v(2.0, 2.0)])
  let dent = [
    v(0.0, 0.0),
    v(4.0, 0.0),
    v(4.0, 2.0),
    v(2.0, 2.0),
    v(2.0, 4.0),
    v(0.0, 4.0),
  ]
  polygon(dent)
  dent.rev_in_place()
  polygon(dent)
  let rng = @random.Rng::new(2026)
  // Trace an upper edge left to right, then a lower edge right to left.
  // Shuffling half the outlines also exercises crossing edges.
  for i in 0..<60 {
    let width = 2 + rng.below(14)
    let points = Array::makei(2 * width, j => {
      if j < width {
        v(j.to_double(), rng.between(9.0, 16.0))
      } else {
        v((2 * width - j - 1).to_double(), rng.between(0.0, 7.0))
      }
    })
    if i % 2 == 1 {
      rng.shuffle(points)
    }
    polygon(points)
  }
  let zero = @math3d.Vec3::zero()
  let vec = @math3d.Vec3::new
  sweeps(zero, zero, 1.0, zero, zero, 1.0)
  sweeps(zero, zero, 1.0, vec(4.0, 0.0, 0.0), zero, 0.5)
  sweeps(zero, vec(4.0, 0.0, 0.0), 0.5, vec(2.0, 1.0, 0.0), zero, 0.5)
  sweeps(zero, vec(-3.0, 0.0, 0.0), 0.5, vec(-4.0, 0.0, 0.0), zero, 0.5)
  let n = () => rng.between(-6.0, 6.0)
  for i in 0..<128 {
    let a = if i == 0 { zero } else { vec(n(), n(), n()) }
    let b = vec(n(), n(), n())
    let p = v(a.x, a.y)
    let q = v(b.x, b.y)
    let r = @math3d.Quaternion::new(a.x, a.y, a.z, n())
    let t = @math3d.Quaternion::new(b.x, b.y, b.z, n())
    example(
      "vector",
      [Json(xyz(a)), Json(xyz(b)), Json(quat(r)), Json(quat(t))],
      [
        Json(xy(p.add(q))),
        Json(xy(p.sub(q))),
        Json(p.dot(q)),
        Json(p.cross(q)),
        Json(p.length()),
        Json(p.distance(q)),
        Json(xy(p.normalize())),
        Json(xy(p.lerp(q, 0.3))),
        Json(xy(p.reflect(q))),
        Json(xyz(a.cross(b))),
        Json(a.dot(b)),
        Json(xyz(a.normalize())),
        Json(quat(r.normalize())),
        Json(quat(r.multiply(t))),
        Json(xyz(r.normalize().rotate_vec3(b))),
      ],
    )
    sweeps(
      a,
      vec(n(), n(), n()),
      rng.unit(),
      b,
      vec(n(), n(), n()),
      rng.unit() * 2.0,
    )
  }
}
