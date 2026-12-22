///|
let wolf_skeleton : @skeleton3d.Skeleton = @procedural3d.build_quadruped_skeleton(
  @procedural3d.default_quadruped_proportions(),
)

///|
let wolf_mesh : EnemyMeshData = build_wolf_mesh()

///|
fn build_wolf_mesh() -> EnemyMeshData {
  let fur = @procedural3d.RigidGeometry::new()
  let dark = @procedural3d.RigidGeometry::new()
  let cream = @procedural3d.RigidGeometry::new()
  let black = @procedural3d.RigidGeometry::new()
  let amber = @procedural3d.RigidGeometry::new()
  let v = @math3d.Vec3::new
  // Raised withers, a pinched flank and a dark ridge split the spine.
  fur.loft(
    0.0,
    -0.078,
    [
      (0.432, 0.123, 0.326),
      (0.569, 0.211, 0.507),
      (0.735, 0.195, 0.508),
      (0.823, 0.101, 0.381),
    ],
    10,
    1,
  )
  dark.segment(v(0.0, 0.708, -0.469), v(0.0, 0.832, 0.315), 0.109, 0.121, 8, 1)
  fur.loft(
    0.0,
    0.229,
    [
      (0.331, 0.101, 0.143),
      (0.535, 0.246, 0.26),
      (0.719, 0.269, 0.281),
      (0.865, 0.136, 0.168),
    ],
    10,
    1,
  )
  fur.segment(v(0.0, 0.62, 0.298), v(0.0, 0.791, 0.602), 0.263, 0.172, 8, 2)
  cream.segment(v(0.0, 0.435, 0.384), v(0.0, 0.711, 0.658), 0.136, 0.118, 7, 2)
  for i in 0..<7 {
    let t = i.to_double() / 6.0
    spur(
      dark,
      2,
      v(0.0, 0.865 - 0.146 * t, 0.48 - t * 0.571),
      v(0.0, 1.034 - t * 0.157, 0.259 - t * 0.631),
      0.117 - 0.028 * t,
    )
  }
  // The lower jaw is its own bone. The upper teeth travel with the skull.
  fur.loft(
    0.0,
    0.681,
    [
      (0.651, 0.094, 0.103),
      (0.763, 0.203, 0.177),
      (0.87, 0.188, 0.194),
      (0.968, 0.081, 0.105),
    ],
    9,
    3,
  )
  cream.segment(v(0.0, 0.771, 0.743), v(0.0, 0.727, 1.073), 0.113, 0.068, 8, 3)
  fur.segment(v(0.0, 0.823, 0.78), v(0.0, 0.751, 1.069), 0.084, 0.045, 6, 3)
  black.loft(
    0.0,
    1.069,
    [(0.709, 0.053, 0.054), (0.762, 0.079, 0.078), (0.79, 0.039, 0.043)],
    7,
    3,
  )
  cream.segment(v(0.0, 0.67, 0.751), v(0.0, 0.639, 1.05), 0.082, 0.044, 7, 4)
  black.segment(v(0.0, 0.683, 0.793), v(0.0, 0.683, 1.059), 0.081, 0.048, 6, 4)
  for s in [-1.0, 1.0] {
    spur(dark, 3, v(s * 0.125, 0.88, 0.628), v(s * 0.24, 1.171, 0.481), 0.13)
    spur(fur, 3, v(s * 0.138, 0.898, 0.699), v(s * 0.23, 1.126, 0.529), 0.079)
    black.segment(
      v(s * 0.077, 0.829, 0.852),
      v(s * 0.173, 0.863, 0.774),
      0.033,
      0.042,
      5,
      3,
    )
    amber.segment(
      v(s * 0.089, 0.827, 0.879),
      v(s * 0.158, 0.852, 0.826),
      0.015,
      0.01,
      5,
      3,
    )
    dark.segment(
      v(s * 0.059, 0.851, 0.861),
      v(s * 0.167, 0.892, 0.734),
      0.025,
      0.046,
      6,
      3,
    )
    for i in 0..<4 {
      let t = i.to_double()
      // Cheek tufts and a splayed, two-tone mane.
      spur(
        if i == 0 {
          dark
        } else {
          cream
        },
        3,
        v(s * 0.146, 0.809 - t * 0.037, 0.72),
        v(s * (0.293 - t * 0.019), 0.809 - t * 0.083, 0.531),
        0.058,
      )
      spur(
        fur,
        2,
        v(s * 0.171, 0.782 - t * 0.067, 0.484),
        v(s * (0.357 - t * 0.028), 0.897 - t * 0.18, 0.202),
        0.105,
      )
      spur(
        dark,
        2,
        v(s * 0.17, 0.761 - t * 0.047, 0.348),
        v(s * 0.307, 0.929 - t * 0.163, -0.007),
        0.094,
      )
      spur(
        cream,
        2,
        v(s * 0.079, 0.596 - t * 0.037, 0.489),
        v(s * (0.163 - t * 0.022), 0.441 - t * 0.034, 0.455),
        0.062,
      )
    }
    for z in [0.886, 0.956, 1.021] {
      spur(
        cream,
        3,
        v(s * 0.066, 0.718, z),
        v(s * 0.059, if z > 1.0 { 0.604 } else { 0.65 }, z - 0.023),
        0.02,
      )
    }
    let fore = if s < 0.0 { 7 } else { 9 }
    let rear = if s < 0.0 { 11 } else { 13 }
    let x = s * 0.21
    fur.segment(v(x, 0.683, 0.324), v(x, 0.315, 0.38), 0.13, 0.069, 7, fore)
    dark.segment(v(x, 0.39, 0.37), v(x, 0.291, 0.38), 0.085, 0.064, 6, fore)
    cream.segment(
      v(x, 0.316, 0.38),
      v(x, 0.069, 0.441),
      0.056,
      0.045,
      6,
      fore + 1,
    )
    fur.segment(v(x, 0.648, -0.403), v(x, 0.381, -0.454), 0.141, 0.12, 7, rear)
    dark.segment(
      v(x, 0.425, -0.436),
      v(x, 0.215, -0.591),
      0.102,
      0.054,
      6,
      rear,
    )
    cream.segment(
      v(x, 0.24, -0.59),
      v(x, 0.071, -0.402),
      0.051,
      0.041,
      6,
      rear + 1,
    )
    // Hind paws pitch furthest at push-off, so their toes and claws are shorter.
    for
      (z, bone, toe_reach, claw_reach, claw_tip) in [
        (0.473, fore + 1, 0.071, 0.159, 0.015),
        (-0.377, rear + 1, 0.06, 0.138, 0.022),
      ] {
      dark.loft(
        x,
        z,
        [(0.0, 0.081, 0.112), (0.059, 0.089, 0.103), (0.12, 0.051, 0.06)],
        7,
        bone,
      )
      for toe in [-1.0, 0.0, 1.0] {
        let dx = x + toe * 0.049
        fur.loft(
          dx,
          z + toe_reach,
          [(0.003, 0.03, 0.056), (0.049, 0.035, 0.055), (0.075, 0.02, 0.031)],
          5,
          bone,
        )
        spur(
          cream,
          bone,
          v(dx, 0.04, z + toe_reach + 0.041),
          v(dx, claw_tip, z + claw_reach),
          0.015,
        )
      }
    }
    for i in 0..<4 {
      let t = i.to_double()
      spur(
        if i == 0 {
          dark
        } else {
          fur
        },
        5,
        v(s * 0.068, 0.622 - t * 0.054, -0.535 - t * 0.092),
        v(s * 0.138, 0.472 - t * 0.094, -0.768 - t * 0.09),
        0.075,
      )
      spur(
        if i < 2 {
          fur
        } else {
          dark
        },
        6,
        v(s * 0.048, 0.387 - t * 0.033, -0.902 - t * 0.046),
        v(s * (0.118 - t * 0.03), 0.32 - t * 0.052, -1.141 - t * 0.059),
        0.083,
      )
    }
  }
  fur.segment(v(0.0, 0.62, -0.489), v(0.0, 0.387, -0.919), 0.108, 0.142, 7, 5)
  spur(dark, 6, v(0.0, 0.399, -0.9), v(0.0, 0.237, -1.364), 0.161)
  combine_enemy_parts([
    monster_material("ash fur", fur, 0x84939C),
    monster_material("charcoal guard hair", dark, 0x30404A),
    monster_material("pale muzzle and paws", cream, 0xB9B9A6),
    monster_material("nose and mouth", black, 0x192128),
    monster_material("amber eyes", amber, 0xFF9333),
  ])
}
