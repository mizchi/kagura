///|
let zombie_mesh : EnemyMeshData = build_zombie_mesh()

///|
/// An unarmed body on the shared biped rig: gaunt face, torn work clothes and one bare foot.
fn build_zombie_mesh() -> EnemyMeshData {
  let skin = @procedural3d.RigidGeometry::new()
  let cloth = @procedural3d.RigidGeometry::new()
  let dark = @procedural3d.RigidGeometry::new()
  let eyes = @procedural3d.RigidGeometry::new()
  let defaults = @procedural3d.default_biped_proportions()
  let base = @procedural3d.build_biped_base({ ..defaults, limb_radius: 0.058, })
  let v = @math3d.Vec3::new
  skin.append(base.arms)
  skin.segment(v(0.0, 0.631, 0.0), v(0.0, 0.797, 0.047), 0.095, 0.069, 7, 1)
  skin.loft(
    0.0,
    0.041,
    [
      (0.747, 0.079, 0.072),
      (0.857, 0.142, 0.131),
      (0.951, 0.138, 0.12),
      (1.023, 0.063, 0.082),
    ],
    8,
    2,
  )
  skin.loft(
    0.014,
    0.119,
    [(0.699, 0.063, 0.057), (0.743, 0.081, 0.069), (0.799, 0.087, 0.049)],
    7,
    2,
  )
  facet(dark, 2, 0.012, 0.778, 0.172, 0.076, 0.043, 0.056, 0.018)
  spur(skin, 2, v(0.0, 0.87, 0.163), v(0.005, 0.812, 0.225), 0.034)
  for s in [-1.0, 1.0] {
    let y = 0.881 - s * 0.018
    facet(dark, 2, s * 0.061, y, 0.158, 0.058, 0.042, 0.05, 0.027)
    facet(eyes, 2, s * 0.06, y, 0.185, 0.023, 0.014, 0.011, 0.009)
    skin.segment(
      v(0.016 * s, y + 0.029, 0.17),
      v(0.141 * s, y + 0.049, 0.12),
      0.024,
      0.031,
      5,
      2,
    )
    spur(skin, 2, v(0.12 * s, 0.867, 0.04), v(s * 0.171, 0.807, 0.013), 0.04)
    for i in 0..<3 {
      let t = i.to_double()
      spur(
        dark,
        2,
        v(s * 0.094, 0.957, 0.086 - 0.055 * t),
        v(s * (0.142 + t * 0.017), 0.863 - 0.081 * t, 0.021 - t * 0.086),
        0.047,
      )
    }
    let thigh = if s < 0.0 { 7 } else { 9 }
    let shin = thigh + 1
    let arm = if s < 0.0 { 3 } else { 5 }
    let x = s * 0.105
    dark.loft(
      x,
      0.0,
      [(0.209, 0.069, 0.076), (0.33, 0.082, 0.085), (0.443, 0.078, 0.069)],
      7,
      thigh,
    )
    skin.segment(v(x, 0.252, 0.0), v(x, 0.044, 0.025), 0.054, 0.032, 7, shin)
    facet(skin, shin, x, 0.204, 0.052, 0.038, 0.041, 0.053, 0.016)
    if s < 0.0 {
      dark.loft(
        x,
        0.039,
        [(0.0, 0.075, 0.123), (0.061, 0.083, 0.117), (0.106, 0.058, 0.076)],
        7,
        shin,
      )
      cloth.segment(
        v(-0.193, 0.67, 0.0),
        v(-0.255, 0.545, 0.022),
        0.106,
        0.071,
        7,
        arm,
      )
      for i in 0..<3 {
        let z = (i - 1).to_double() * 0.044
        spur(
          cloth,
          arm,
          v(-0.283, 0.595, z),
          v(-0.326, 0.459 + z, z + 0.051),
          0.038,
        )
      }
    } else {
      skin.loft(
        x,
        0.062,
        [(0.0, 0.063, 0.113), (0.046, 0.071, 0.106), (0.073, 0.049, 0.048)],
        7,
        shin,
      )
      skin.segment(
        v(0.139, 0.655, 0.0),
        v(0.242, 0.635, 0.0),
        0.075,
        0.082,
        6,
        arm,
      )
    }
    skin.loft(
      s * 0.269,
      0.07,
      [(0.288, 0.068, 0.041), (0.356, 0.059, 0.061), (0.409, 0.047, 0.055)],
      6,
      arm + 1,
    )
    for i in 0..<4 {
      let dx = (i.to_double() - 1.5) * 0.032
      let root = v(s * 0.269 + dx, 0.304, 0.091)
      let bend = v(s * 0.269 + dx * 1.36, 0.217 + dx.abs(), 0.112)
      skin.segment(root, bend, 0.02, 0.014, 5, arm + 1)
      spur(
        skin,
        arm + 1,
        bend,
        v(bend.x - s * 0.009, bend.y - 0.03, 0.149),
        0.016,
      )
    }
  }
  cloth.loft(
    0.0,
    -0.007,
    [
      (0.342, 0.187, 0.136),
      (0.493, 0.143, 0.113),
      (0.651, 0.202, 0.139),
      (0.725, 0.103, 0.088),
    ],
    8,
    1,
  )
  dark.loft(0.0, 0.0, [(0.416, 0.181, 0.141), (0.461, 0.17, 0.129)], 8, 1)
  dark.segment(
    v(-0.184, 0.701, 0.066),
    v(0.096, 0.443, 0.116),
    0.041,
    0.024,
    5,
    1,
  )
  for i in 0..<12 {
    let a = i.to_double() * @math.PI / 6.0
    let b = a + 0.52
    drape(
      cloth,
      1,
      v(@math.sin(a) * 0.16, 0.429, @math.cos(a) * 0.132),
      v(@math.sin(b) * 0.16, 0.429, @math.cos(b) * 0.132),
      v(@math.sin(b) * 0.214, 0.31, @math.cos(b) * 0.156),
      v(
        @math.sin(a) * 0.21,
        0.214 + (i % 3).to_double() * 0.038,
        @math.cos(a) * 0.169,
      ),
    )
  }
  dark.loft(
    0.0,
    -0.019,
    [(0.899, 0.136, 0.101), (0.99, 0.114, 0.128), (1.046, 0.057, 0.076)],
    8,
    2,
  )
  let parts = [
    monster_material("ashen_skin", skin, 0xADBE96),
    monster_material("torn_tunic", cloth, 0x426768),
    monster_material("hair_and_trousers", dark, 0x393A32),
    monster_material("clouded_eyes", eyes, 0xE7EAB2),
  ]
  combine_enemy_parts(parts)
}
