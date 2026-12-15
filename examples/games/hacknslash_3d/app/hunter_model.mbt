// Original hunter design. Ring lofts and named rigid parts follow the vocabulary
// of mizchi/modeling-playground/modeling/{lowpoly,primitives}.ts (aa7ab3e).
// No traveler geometry, facial features, textures or runtime dependencies.

///|
struct CharacterPart {
  name : String
  mesh : @mesh3d.Mesh3D
  skin : @skeleton3d.SkinData
  packed : Array[Double]
  color : @math3d.Vec4
}

///|
fn finish_hunter_part(
  geometry : @procedural3d.RigidGeometry,
  name : String,
  color : Int32,
) -> CharacterPart {
  actor_surface(geometry, name)
  let mesh = geometry.build_mesh()
  let skin = geometry.build_skin()
  right_handed_hunter_part({
    name,
    mesh,
    skin,
    packed: @skeleton3d.build_skinned_vertex_data(mesh, skin),
    color: hex_to_vec4(color),
  })
}

///|
fn build_hunter_parts() -> Array[CharacterPart] {
  let coat = @procedural3d.RigidGeometry::new()
  let leather = @procedural3d.RigidGeometry::new()
  let hat = @procedural3d.RigidGeometry::new()
  let trim = @procedural3d.RigidGeometry::new()
  let cloth = @procedural3d.RigidGeometry::new()
  let eyes = @procedural3d.RigidGeometry::new()
  let shadow = @procedural3d.RigidGeometry::new()
  let steel = @procedural3d.RigidGeometry::new()
  let v = @math3d.Vec3::new
  // Tapered waist, overlapping cuirass, broad shoulder line.
  coat.loft(
    0.0,
    0.0,
    [
      (0.72, 0.219, 0.149),
      (0.93, 0.163, 0.118),
      (1.16, 0.235, 0.154),
      (1.23, 0.217, 0.118),
      (1.29, 0.098, 0.083),
    ],
    12,
    1,
  )
  steel.loft(
    0.0,
    0.0,
    [(1.025, 0.179, 0.137), (1.17, 0.244, 0.161), (1.24, 0.213, 0.132)],
    10,
    1,
  )
  leather.loft(0.0, 0.0, [(0.842, 0.211, 0.149), (0.943, 0.187, 0.137)], 12, 1)
  trim.loft(0.0, 0.0, [(0.872, 0.209, 0.154), (0.888, 0.207, 0.152)], 12, 1)
  facet(trim, 1, 0.0, 0.897, 0.149, 0.066, 0.063, 0.066, 0.024)
  facet(coat, 1, 0.0, 0.897, 0.169, 0.038, 0.04, 0.04, 0.01)
  leather.segment(
    v(-0.171, 1.235, 0.104),
    v(0.129, 0.917, 0.131),
    0.047,
    0.032,
    6,
    1,
  )
  trim.segment(
    v(-0.18, 1.235, 0.136),
    v(0.113, 0.916, 0.162),
    0.009,
    0.007,
    4,
    1,
  )
  // A raised collar, deep eye recess and a folded lower face wrap.
  shadow.loft(
    0.0,
    0.012,
    [
      (1.323, 0.07, 0.092),
      (1.404, 0.118, 0.119),
      (1.514, 0.133, 0.127),
      (1.575, 0.109, 0.108),
      (1.6, 0.061, 0.068),
    ],
    10,
    5,
  )
  cloth.loft(
    0.0,
    0.01,
    [(1.31, 0.096, 0.11), (1.365, 0.143, 0.15), (1.412, 0.129, 0.136)],
    10,
    5,
  )
  facet(cloth, 5, 0.0, 1.39, 0.145, 0.091, 0.045, 0.079, 0.035)
  cloth.loft(
    0.0,
    0.0,
    [(1.2, 0.202, 0.151), (1.274, 0.237, 0.184), (1.345, 0.168, 0.16)],
    12,
    1,
  )
  facet(cloth, 1, -0.032, 1.249, 0.163, 0.131, 0.074, 0.157, 0.036)
  for side in [-1.0, 1.0] {
    let left = side < 0.0
    let arm = if left { 6 } else { 2 }
    let hand = arm + 1
    let shin = if left { 9 } else { 11 }
    let tail = if left { 12 } else { 13 }
    let x = side * 0.115
    let wrist = side * 0.319
    // A high boot has a projecting foot, a cinched ankle and a flared cuff.
    leather.loft(
      x,
      0.05,
      [
        (0.0, 0.092, 0.159),
        (0.04, 0.096, 0.16),
        (0.087, 0.087, 0.142),
        (0.117, 0.074, 0.083),
      ],
      8,
      shin,
    )
    steel.loft(
      x,
      0.119,
      [(0.032, 0.09, 0.102), (0.068, 0.087, 0.094), (0.094, 0.051, 0.057)],
      8,
      shin,
    )
    leather.loft(
      x,
      0.0,
      [
        (0.06, 0.081, 0.088),
        (0.152, 0.067, 0.07),
        (0.32, 0.094, 0.099),
        (0.419, 0.089, 0.092),
      ],
      8,
      shin,
    )
    coat.loft(x, 0.0, [(0.347, 0.099, 0.102), (0.426, 0.112, 0.111)], 8, shin)
    for y in [0.153, 0.36] {
      let r = if y < 0.2 { 0.079 } else { 0.105 }
      trim.loft(x, 0.0, [(y, r, r), (y + 0.019, r, r)], 8, shin)
    }
    facet(steel, shin, x, 0.37, 0.104, 0.08, 0.093, 0.15, 0.038)
    facet(trim, shin, x, 0.37, 0.139, 0.023, 0.044, 0.054, 0.009)
    // The hem opens at the front and drops behind the knees. Alternating
    // radii cut folds into the silhouette even with the camera overhead.
    fn pleat(i : Int32, t : Double) -> @math3d.Vec3 {
      let a = 0.13 + i.to_double() * 0.37 + t * (0.32 - i.to_double() * 0.048)
      let fold = if i % 2 == 0 { 0.0 } else { 0.035 }
      let drop = 0.199 + i.to_double() * 0.055 + fold
      let radius = 0.208 + t * (0.14 + fold)
      v(
        side * @math.sin(a) * radius,
        0.872 - t * drop,
        @math.cos(a) * (radius - 0.052) - t * t * 0.119,
      )
    }
    for i in 0..<8 {
      for (a, b) in [(0.0, 0.47), (0.47, 0.949), (0.949, 1.0)] {
        let fabric = if a > 0.9 {
          if i < 2 {
            trim
          } else {
            cloth
          }
        } else if i == 0 {
          leather
        } else {
          coat
        }
        drape(
          fabric,
          tail,
          pleat(i, a),
          pleat(i + 1, a),
          pleat(i + 1, b),
          pleat(i, b),
        )
      }
    }
    leather.segment(
      v(side * 0.157, 0.885, 0.101),
      v(side * 0.209, 0.753, 0.121),
      0.067,
      0.075,
      6,
      1,
    )
    facet(trim, 1, side * 0.185, 0.826, 0.18, 0.027, 0.025, 0.035, 0.011)
    // Layered asymmetric shoulders and articulated bracers.
    coat.segment(
      v(side * 0.24, 1.231, 0.0),
      v(side * 0.30, 0.919, 0.02),
      0.091,
      0.063,
      8,
      arm,
    )
    let size = if left { 1.11 } else { 0.94 }
    for i in 0..<2 {
      let y = 1.087 + i.to_double() * 0.085
      let r = (0.113 + 0.019 * i.to_double()) * size
      let cx = side * (0.282 - 0.026 * i.to_double())
      steel.loft(
        cx,
        0.0,
        [
          (y, r, r),
          (y + 0.064, r * 0.9, r * 0.94),
          (y + 0.112, r * 0.47, r * 0.51),
        ],
        8,
        arm,
      )
      trim.loft(cx, 0.0, [(y, r + 0.006, r + 0.006), (y + 0.017, r, r)], 8, arm)
    }
    facet(
      trim,
      arm,
      side * 0.266,
      1.196,
      0.124 * size,
      0.037,
      0.047,
      0.061,
      0.02,
    )
    leather.segment(
      v(side * 0.30, 0.967, 0.019),
      v(wrist, 0.718, 0.071),
      0.074,
      0.057,
      8,
      hand,
    )
    steel.segment(
      v(side * 0.305, 0.906, 0.031),
      v(wrist, 0.765, 0.065),
      0.089,
      0.071,
      8,
      hand,
    )
    trim.loft(
      wrist,
      0.067,
      [(0.73, 0.075, 0.073), (0.759, 0.078, 0.074)],
      8,
      hand,
    )
    facet(trim, hand, wrist, 0.858, 0.123, 0.044, 0.086, 0.073, 0.02)
    leather.loft(
      wrist,
      0.08,
      [(0.615, 0.048, 0.051), (0.676, 0.068, 0.078), (0.746, 0.058, 0.059)],
      7,
      hand,
    )
    leather.segment(
      v(wrist - side * 0.038, 0.711, 0.101),
      v(wrist - side * 0.048, 0.659, 0.142),
      0.028,
      0.019,
      5,
      hand,
    )
    // Fine ember slits under the brim.
    eyes.segment(
      v(side * 0.023, 1.448, 0.144),
      v(side * 0.084, 1.465, 0.122),
      0.011,
      0.006,
      4,
      5,
    )
  }
  // Three upswept corners, a rolled edge, a pinched crown and a swept plume.
  fn brim(i : Int32, outer : Bool, lift : Double) -> @math3d.Vec3 {
    let a = i.to_double() * @math.PI / 12.0
    let point = @math.cos(a * 3.0)
    let r = if outer { 0.323 + point * 0.06 } else { 0.151 }
    let y = if outer {
      1.573 - point * 0.058 - @math.cos(a) * 0.007
    } else {
      1.515
    }
    v(@math.sin(a) * r, y + lift, @math.cos(a) * r)
  }
  for i in 0..<24 {
    drape(
      hat,
      5,
      brim(i, false, 0.0),
      brim(i, true, 0.0),
      brim(i + 1, true, 0.0),
      brim(i + 1, false, 0.0),
    )
    drape(
      trim,
      5,
      brim(i, true, -0.014),
      brim(i, true, 0.006),
      brim(i + 1, true, 0.006),
      brim(i + 1, true, -0.014),
    )
  }
  hat.loft(
    0.0,
    -0.012,
    [
      (1.50, 0.185, 0.182),
      (1.625, 0.164, 0.162),
      (1.683, 0.124, 0.139),
      (1.691, 0.082, 0.112),
    ],
    12,
    5,
  )
  leather.loft(
    0.0,
    -0.012,
    [(1.538, 0.186, 0.184), (1.589, 0.178, 0.171)],
    12,
    5,
  )
  facet(trim, 5, 0.0, 1.579, 0.168, 0.051, 0.067, 0.053, 0.023)
  facet(hat, 5, 0.0, 1.579, 0.186, 0.018, 0.033, 0.026, 0.009)
  trim.segment(
    v(-0.149, 1.574, 0.016),
    v(-0.256, 1.783, -0.225),
    0.014,
    0.004,
    5,
    5,
  )
  for i in 0..<7 {
    let t = i.to_double() / 7.0
    let root = v(-0.162 - t * 0.097, 1.601 + t * 0.182, -0.015 - t * 0.21)
    spur(
      if i % 3 == 0 {
        leather
      } else {
        hat
      },
      5,
      root,
      root.add(v(-0.065, 0.104 - t * 0.085, -0.125)),
      0.04 - t * 0.022,
    )
  }
  [
    finish_hunter_part(coat, "coat", 0x282537),
    finish_hunter_part(leather, "leather", 0x613C30),
    finish_hunter_part(hat, "hat", 0x242435),
    finish_hunter_part(trim, "brass", 0xE3AE61),
    finish_hunter_part(cloth, "cloth", 0xBF271F),
    finish_hunter_part(eyes, "eyes", 0xFF813C),
    finish_hunter_part(shadow, "shadow", 0x100F19),
    finish_hunter_part(steel, "steel", 0x4E6474),
  ]
}

///|
fn combine_hunter_parts(
  parts : Array[CharacterPart],
) -> (@mesh3d.Mesh3D, @skeleton3d.SkinData) {
  let data = @procedural3d.RigidGeometry::new()
  for part in parts {
    let base = data.vertices.length() / 8
    data.vertices.append(part.mesh.vertex_data)
    for index in part.mesh.indices {
      data.indices.push(base + index)
    }
    data.joints.append(part.skin.joint_indices)
    data.weights.append(part.skin.weights)
  }
  let skin : @skeleton3d.SkinData = {
    joint_indices: data.joints,
    weights: data.weights,
    vertex_count: data.vertices.length() / 8,
  }
  (@mesh3d.Mesh3D::new(data.vertices, data.indices), skin)
}

///|
/// Two strips tied to the torso joint. Bake the folds once, so changes in
/// wind phase reuse the same buffers, bones and animation pose every cycle.
let hunter_scarf : Array[CharacterPart] = Array::makei(24, frame => {
  let phase = frame.to_double() * @math.PI / 12.0
  let silk = @procedural3d.RigidGeometry::new()
  for side in [-1.0, 1.0] {
    fn point(step : Int32, edge : Double) -> @math3d.Vec3 {
      let t = step.to_double() / 12.0
      let fold = phase - 6.0 * t + 0.45 * side
      let width = (0.078 + 0.019 * side) * (1.0 - 0.46 * t)
      let reach = t * (0.88 + 0.17 * side)
      @math3d.Vec3::new(
        -0.08 +
        side * (0.07 + t * 0.11) +
        reach * (0.34 + 0.25 * @math.sin(fold)) +
        edge * width,
        1.304 -
        reach * 0.54 +
        t * 0.136 * @math.cos(fold) +
        edge * width * 0.55 * @math.cos(fold + 0.65),
        -0.17 - reach + edge * t * 0.043,
      )
    }
    for i in 0..<12 {
      let a = point(i, -1.0)
      let b = point(i, 1.0)
      let c = point(i + 1, 1.0)
      let d = point(i + 1, -1.0)
      drape(silk, 1, a, b, c, d)
    }
  }
  finish_hunter_part(silk, "scarf", 0xBD241E)
})
