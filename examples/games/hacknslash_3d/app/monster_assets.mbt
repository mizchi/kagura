// Species are decorations over a shared, colorless 12-joint biped.
// Bodies contain species, clothing and armor only; equipment is composed separately.

///|
struct EnemyMaterialPart {
  name : String
  geometry : @scene3d.SkinnedMeshAsset
  color : @math3d.Vec4
}

///|
fn monster_material(
  name : String,
  geometry : @procedural3d.RigidGeometry,
  color : Int32,
) -> EnemyMaterialPart {
  actor_surface(geometry, name)
  let mesh = geometry.build_mesh()
  let skin = geometry.build_skin()
  {
    name,
    geometry: @scene3d.SkinnedMeshAsset::new(mesh, skin),
    color: hex_to_vec4(color),
  }
}

///|
fn monster_ear(
  g : @procedural3d.RigidGeometry,
  root : @math3d.Vec3,
  tip : @math3d.Vec3,
  half_height : Double,
) -> Unit {
  let a = root.add(@math3d.Vec3::new(0.0, half_height, -0.015))
  let b = root.add(@math3d.Vec3::new(0.0, -half_height, 0.025))
  let c = root.add(@math3d.Vec3::new(0.0, 0.0, -0.11))
  g.triangle(a, tip, b, 2)
  g.triangle(b, tip, c, 2)
  g.triangle(c, tip, a, 2)
  g.triangle(a, b, c, 2)
}

///|
fn monster_eyes(
  dark : @procedural3d.RigidGeometry,
  glow : @procedural3d.RigidGeometry,
  brow : @procedural3d.RigidGeometry,
  y : Double,
  z : Double,
  skull : Bool,
) -> Unit {
  let v = @math3d.Vec3::new
  for side in [-1.0, 1.0] {
    let x = side * 0.064
    facet(
      dark,
      2,
      x,
      y,
      z,
      0.061,
      0.048,
      if skull {
        0.051
      } else {
        0.033
      },
      0.021,
    )
    glow.segment(
      v(side * 0.043, y - 0.006, z + 0.019),
      v(side * 0.086, y + 0.01, z + 0.018),
      0.012,
      0.009,
      4,
      2,
    )
    brow.segment(
      v(side * 0.014, y + 0.026, z + 0.011),
      v(side * 0.132, y + 0.069, z - 0.028),
      0.02,
      0.036,
      5,
      2,
    )
  }
}

///|
fn build_monster_mesh_data(
  species : @game.EnemySpecies,
  armor~ : Int32 = 0,
) -> EnemyMeshData {
  if species == @game.Zombie {
    return zombie_mesh
  }
  let goblin = species == @game.Goblin
  let kobold = species == @game.Kobold
  let defaults = @procedural3d.default_biped_proportions()
  let base = @procedural3d.build_biped_base({
    ..defaults,
    torso_width: if goblin {
      0.185
    } else {
      0.148
    },
    limb_radius: if goblin {
      0.068
    } else if kobold {
      0.056
    } else {
      0.032
    },
  })
  let flesh = @procedural3d.RigidGeometry::new()
  let cloth = @procedural3d.RigidGeometry::new()
  let dark = @procedural3d.RigidGeometry::new()
  let iron = @procedural3d.RigidGeometry::new()
  let glow = @procedural3d.RigidGeometry::new()
  let v = @math3d.Vec3::new
  flesh.append(base.arms)
  for side in [-1.0, 1.0] {
    let arm = if side < 0.0 { 3 } else { 5 }
    let shin = if side < 0.0 { 8 } else { 10 }
    let x = side * 0.105
    let hand = side * 0.26
    let r = if goblin { 0.079 } else if kobold { 0.062 } else { 0.046 }
    dark.segment(
      v(hand, 0.482, 0.031),
      v(hand, 0.399, 0.045),
      r,
      r * 0.91,
      6,
      arm + 1,
    )
    iron.loft(
      hand,
      0.043,
      [(0.412, r + 0.005, r + 0.005), (0.43, r + 0.006, r + 0.006)],
      6,
      arm + 1,
    )
    facet(iron, shin, x, 0.213, r, 0.059, 0.057, 0.095, 0.023)
    // Worn hems follow the hips instead of rotating with the leg.
    let a = v(0.0, 0.45, 0.137)
    let b = v(side * 0.137, 0.445, 0.089)
    let c = v(side * 0.112, 0.299 + 0.039 * side, 0.144)
    let d = v(side * 0.014, 0.216, 0.187)
    drape(cloth, 1, a, b, c, d)
    drape(
      cloth,
      1,
      b,
      v(side * 0.161, 0.446, -0.078),
      v(side * 0.195, 0.258, -0.102),
      c,
    )
    if goblin || kobold {
      dark.loft(
        x,
        0.035,
        [(0.0, 0.081, 0.121), (0.074, 0.085, 0.115), (0.136, 0.072, 0.066)],
        6,
        shin,
      )
      flesh.segment(
        v(side * 0.158, 0.654, 0.0),
        v(side * 0.246, 0.652, 0.006),
        0.083,
        r + 0.005,
        6,
        arm,
      )
    }
  }
  dark.loft(0.0, 0.0, [(0.416, 0.181, 0.143), (0.472, 0.187, 0.151)], 8, 1)
  facet(iron, 1, 0.0, 0.441, 0.149, 0.049, 0.043, 0.063, 0.027)
  if goblin || kobold {
    flesh.append(base.torso)
    dark.append(base.legs)
    cloth.loft(
      0.0,
      -0.016,
      [(0.616, 0.169, 0.137), (0.688, 0.222, 0.171), (0.754, 0.117, 0.128)],
      8,
      1,
    )
    dark.segment(
      v(-0.153, 0.674, 0.113),
      v(0.109, 0.456, 0.115),
      0.034,
      0.031,
      5,
      1,
    )
    if goblin {
      // Folded ears, a long hooked nose and two mismatched tusks.
      flesh.loft(
        0.0,
        0.027,
        [
          (0.717, 0.096, 0.094),
          (0.798, 0.133, 0.144),
          (0.926, 0.181, 0.147),
          (0.998, 0.146, 0.131),
          (1.039, 0.065, 0.068),
        ],
        9,
        2,
      )
      flesh.loft(
        0.0,
        0.126,
        [(0.723, 0.061, 0.059), (0.777, 0.115, 0.09), (0.821, 0.102, 0.062)],
        7,
        2,
      )
      dark.segment(
        v(-0.091, 0.793, 0.194),
        v(0.093, 0.804, 0.19),
        0.014,
        0.012,
        5,
        2,
      )
      monster_eyes(dark, glow, flesh, 0.874, 0.164, false)
      spur(flesh, 2, v(0.0, 0.906, 0.148), v(0.0, 0.806, 0.287), 0.058)
      for s in [-1.0, 1.0] {
        monster_ear(
          flesh,
          v(s * 0.137, 0.898, -0.007),
          v(s * 0.444, 1.027, -0.172),
          0.089,
        )
        monster_ear(
          cloth,
          v(s * 0.178, 0.907, 0.014),
          v(s * 0.365, 1.003, -0.117),
          0.039,
        )
        spur(
          iron,
          2,
          v(s * 0.077, 0.765, 0.201),
          v(s * 0.108, 0.855 + s * 0.014, 0.205),
          0.024,
        )
      }
      if armor == 0 {
        // A crimson crest runs down the back of the head.
        for i in 0..<5 {
          let t = i.to_double()
          spur(
            cloth,
            2,
            v(0.0, 1.01 - 0.018 * t, 0.104 - 0.048 * t),
            v(0.0, 1.111 - t * t * 0.009, -0.017 - t * 0.057),
            0.041,
          )
        }
        iron.loft(
          -0.236,
          0.0,
          [(0.621, 0.115, 0.133), (0.716, 0.091, 0.116), (0.753, 0.05, 0.057)],
          6,
          3,
        )
        for z in [-0.062, 0.043] {
          spur(dark, 3, v(-0.283, 0.697, z), v(-0.375, 0.789, z - 0.029), 0.033)
        }
      }
    } else {
      // A lean jackal mask, backswept horns and a three-part hooked tail.
      flesh.loft(
        0.0,
        0.009,
        [
          (0.719, 0.079, 0.073),
          (0.836, 0.148, 0.16),
          (0.964, 0.139, 0.119),
          (1.024, 0.063, 0.053),
        ],
        8,
        2,
      )
      flesh.segment(
        v(0.0, 0.826, 0.104),
        v(0.0, 0.811, 0.327),
        0.108,
        0.061,
        7,
        2,
      )
      dark.loft(
        0.0,
        0.33,
        [(0.785, 0.033, 0.026), (0.826, 0.069, 0.052), (0.856, 0.044, 0.038)],
        6,
        2,
      )
      monster_eyes(dark, glow, flesh, 0.909, 0.146, false)
      for s in [-1.0, 1.0] {
        monster_ear(
          flesh,
          v(s * 0.104, 0.902, -0.027),
          v(s * 0.239, 1.163, -0.148),
          0.065,
        )
        monster_ear(
          dark,
          v(s * 0.133, 0.937, 0.011),
          v(s * 0.214, 1.11, -0.105),
          0.028,
        )
        dark.segment(
          v(s * 0.089, 0.989, 0.002),
          v(s * 0.129, 1.088, -0.117),
          0.049,
          0.033,
          6,
          2,
        )
        spur(
          iron,
          2,
          v(s * 0.129, 1.088, -0.117),
          v(s * 0.115, 1.122, -0.24),
          0.036,
        )
        spur(
          iron,
          2,
          v(s * 0.071, 0.807, 0.252),
          v(s * 0.064, 0.723, 0.263),
          0.022,
        )
        for i in 0..<3 {
          let t = i.to_double()
          spur(
            flesh,
            2,
            v(s * 0.119, 0.862 - t * 0.031, 0.044),
            v(s * (0.219 - 0.02 * t), 0.813 - 0.069 * t, -0.101),
            0.049,
          )
        }
      }
      flesh.segment(
        v(0.0, 0.42, -0.1),
        v(0.02, 0.29, -0.38),
        0.082,
        0.064,
        6,
        11,
      )
      flesh.segment(
        v(0.02, 0.29, -0.38),
        v(0.18, 0.41, -0.63),
        0.068,
        0.046,
        6,
        11,
      )
      spur(dark, 11, v(0.18, 0.41, -0.63), v(0.23, 0.62, -0.69), 0.068)
    }
  } else {
    flesh.append(base.legs)
    // Hollow ribs, shoulder blades, vertebrae and a detached lower jaw.
    flesh.segment(
      v(0.0, 0.378, -0.049),
      v(0.0, 0.761, -0.028),
      0.042,
      0.029,
      6,
      1,
    )
    flesh.loft(
      0.0,
      0.0,
      [(0.355, 0.103, 0.066), (0.412, 0.146, 0.081), (0.443, 0.119, 0.061)],
      6,
      0,
    )
    flesh.segment(
      v(0.0, 0.502, 0.115),
      v(0.0, 0.662, 0.099),
      0.019,
      0.028,
      5,
      1,
    )
    flesh.loft(
      0.0,
      0.014,
      [
        (0.794, 0.074, 0.113),
        (0.87, 0.146, 0.132),
        (0.965, 0.133, 0.128),
        (1.02, 0.078, 0.079),
      ],
      9,
      2,
    )
    flesh.loft(0.0, 0.064, [(0.722, 0.057, 0.071), (0.759, 0.091, 0.089)], 7, 2)
    monster_eyes(dark, glow, flesh, 0.889, 0.138, true)
    facet(dark, 2, 0.0, 0.826, 0.145, 0.023, 0.04, 0.014, 0.014)
    for i in 0..<6 {
      let x = (i.to_double() - 2.5) * 0.023
      flesh.segment(v(x, 0.815, 0.132), v(x, 0.781, 0.144), 0.013, 0.01, 4, 2)
      spur(flesh, 2, v(x, 0.751, 0.143), v(x, 0.776, 0.15), 0.014)
    }
    for s in [-1.0, 1.0] {
      flesh.segment(
        v(s * 0.111, 0.834, 0.013),
        v(s * 0.063, 0.742, 0.087),
        0.026,
        0.022,
        5,
        2,
      )
      flesh.segment(
        v(0.0, 0.652, 0.08),
        v(s * 0.238, 0.682, 0.0),
        0.034,
        0.028,
        5,
        1,
      )
      for y in [0.51, 0.57, 0.629] {
        let rib = v(s * (y - 0.46) * 0.29 + s * 0.11, y + 0.024, 0.039)
        flesh.segment(v(0.0, y, 0.115), rib, 0.02, 0.018, 5, 1)
        flesh.segment(rib, v(s * 0.051, y + 0.029, -0.071), 0.02, 0.019, 5, 1)
      }
      drape(
        cloth,
        1,
        v(0.0, 0.707, -0.068),
        v(s * 0.18, 0.672, -0.042),
        v(s * 0.256, 0.238, -0.221),
        v(0.0, 0.169, -0.257),
      )
    }
    cloth.loft(
      0.0,
      -0.022,
      [(0.641, 0.183, 0.132), (0.697, 0.222, 0.149), (0.756, 0.105, 0.096)],
      8,
      1,
    )
  }
  if armor > 0 {
    let boss = armor == 2
    dark.loft(
      0.0,
      0.0,
      [(0.47, 0.182, 0.144), (0.635, 0.239, 0.167), (0.722, 0.194, 0.147)],
      8,
      1,
    )
    iron.loft(
      0.0,
      0.0,
      [(0.941, 0.195, 0.185), (0.994, 0.183, 0.174), (1.069, 0.073, 0.081)],
      10,
      2,
    )
    dark.loft(0.0, 0.0, [(0.933, 0.199, 0.189), (0.956, 0.205, 0.193)], 10, 2)
    facet(iron, 1, 0.0, 0.644, 0.162, 0.168, 0.088, 0.177, 0.061)
    facet(glow, 1, 0.0, 0.641, 0.221, 0.047, 0.056, 0.088, 0.019)
    for s in [-1.0, 1.0] {
      let arm = if s < 0.0 { 3 } else { 5 }
      let x = s * 0.248
      iron.loft(
        x,
        0.0,
        [(0.602, 0.16, 0.176), (0.713, 0.151, 0.161), (0.805, 0.048, 0.081)],
        8,
        arm,
      )
      dark.loft(x, 0.0, [(0.588, 0.165, 0.176), (0.632, 0.174, 0.179)], 8, arm)
      for i in 0..<3 {
        let t = i.to_double()
        spur(
          dark,
          arm,
          v(x + s * 0.065, 0.741, 0.089 - t * 0.083),
          v(x + s * (0.186 + t * 0.031), 0.837 + t * 0.05, 0.009 - t * 0.132),
          0.05,
        )
      }
      if boss {
        let shin = if s < 0.0 { 8 } else { 10 }
        let leg = s * 0.105
        dark.loft(
          leg,
          0.037,
          [(0.0, 0.09, 0.151), (0.086, 0.095, 0.151), (0.123, 0.066, 0.071)],
          8,
          shin,
        )
        iron.loft(
          leg,
          0.0,
          [(0.071, 0.059, 0.061), (0.206, 0.082, 0.079)],
          7,
          shin,
        )
        iron.loft(
          leg,
          0.113,
          [(0.017, 0.075, 0.088), (0.063, 0.083, 0.091), (0.102, 0.047, 0.053)],
          7,
          shin,
        )
        facet(dark, shin, leg, 0.181, 0.078, 0.066, 0.084, 0.111, 0.026)
        dark.segment(
          v(s * 0.255, 0.538, 0.021),
          v(s * 0.275, 0.333, 0.072),
          0.081,
          0.058,
          7,
          arm + 1,
        )
        iron.loft(
          s * 0.273,
          0.065,
          [(0.314, 0.063, 0.057), (0.353, 0.08, 0.076), (0.397, 0.063, 0.072)],
          6,
          arm + 1,
        )
        facet(
          iron,
          arm + 1,
          s * 0.265,
          0.461,
          0.114,
          0.062,
          0.103,
          0.092,
          0.024,
        )
        for i in 0..<3 {
          let t = i.to_double()
          let dx = s * (0.24 + t * 0.038)
          spur(
            iron,
            arm + 1,
            v(dx, 0.339, 0.103),
            v(dx + s * 0.018, 0.245 + t * 0.009, 0.116),
            0.022,
          )
          facet(
            dark,
            arm,
            x + s * (t - 1.0) * 0.082,
            0.641,
            0.164,
            0.052,
            0.042,
            0.14 - t * 0.028,
            0.037,
          )
        }
        // Raised pewter edges on the long crimson mantle.
        iron.segment(
          v(s * 0.341, 0.569, -0.19),
          v(s * 0.473, 0.109, -0.38),
          0.013,
          0.016,
          4,
          1,
        )
        // A split mantle and a crown of antlers frame the skull.
        drape(
          cloth,
          1,
          v(0.0, 0.789, -0.128),
          v(s * 0.31, 0.712, -0.135),
          v(s * 0.474, 0.111, -0.382),
          v(s * 0.092, 0.031, -0.338),
        )
        iron.segment(
          v(s * 0.141, 1.0, 0.0),
          v(s * 0.291, 1.14, -0.095),
          0.057,
          0.033,
          6,
          2,
        )
        spur(
          iron,
          2,
          v(s * 0.291, 1.14, -0.095),
          v(s * 0.247, 1.367, -0.121),
          0.044,
        )
        spur(
          iron,
          2,
          v(s * 0.27, 1.121, -0.088),
          v(s * 0.389, 1.239, -0.115),
          0.027,
        )
        spur(
          iron,
          2,
          v(s * 0.082, 1.026, 0.039),
          v(s * 0.107, 1.241, 0.027),
          0.05,
        )
        facet(glow, arm, x, 0.691, 0.167, 0.063, 0.072, 0.092, 0.019)
      }
    }
    if boss {
      facet(iron, 2, 0.0, 0.994, 0.164, 0.049, 0.218, 0.115, 0.034)
      facet(glow, 2, 0.0, 1.004, 0.196, 0.021, 0.077, 0.066, 0.009)
    }
  }
  let parts = [
    monster_material(
      if goblin || kobold {
        "skin"
      } else {
        "bone"
      },
      flesh,
      if goblin {
        0x9EBC68
      } else if kobold {
        0xC18A54
      } else {
        0xD2CFB2
      },
    ),
    monster_material("cloth", cloth, if kobold { 0x3F6B73 } else { 0x8B4B43 }),
    monster_material("shadow", dark, if kobold { 0x372B27 } else { 0x293131 }),
    monster_material("iron", iron, 0xA3AAA3),
    monster_material(
      "eyes",
      glow,
      if goblin || kobold {
        0xFFD080
      } else {
        0x8DDCD5
      },
    ),
  ].filter(part => part.geometry.bind_mesh.vertex_count() > 0)
  combine_enemy_parts(parts)
}
