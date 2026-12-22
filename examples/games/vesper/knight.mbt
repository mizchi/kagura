///|
/// Both combatants use a common 1.92 m articulated rig. Negative Z is forward.
const Steel = 0x93a5b6

///|
const Iron = 0x354253

///|
const Hide = 0x392835

///|
const Gold = 0xeab65c

///|
fn armour(boss : Bool) -> @mesh3d.Mesh3D {
  let s = sculpt()
  let steel = if boss { 0x624333 } else { Steel }
  let trim = if boss { 0xffb354 } else { Gold }
  let silk = if boss { 0x1d4756 } else { 0xb9202b }
  s.band(0.74, 0.31, 0.327, 0.22, Iron, depth=0.76)
  for i in 0..<4 {
    let y = i.to_double() * 0.088
    s.band(
      0.98 + y,
      0.097,
      0.236 + y * 0.38,
      0.221 + y * 0.38,
      steel,
      depth=0.74,
    )
    s.band(
      0.98 + y,
      0.013,
      0.242 + y * 0.38,
      0.244 + y * 0.38,
      trim,
      depth=0.75,
    )
  }
  s.band(0.93, 0.076, 0.257, 0.243, Hide, depth=0.83, mat=Cloth)
  s.box(v(0, 0.97, -0.208), 0.125, 0.081, 0.045, trim, mat=Metal)
  s.band(1.22, 0.183, 0.266, 0.37, steel, depth=0.755)
  s.band(1.403, 0.115, 0.37, 0.222, steel, depth=0.755)
  s.band(1.47, 0.087, 0.32, 0.266, silk, depth=0.82, mat=Cloth)
  s.band(1.54, 0.058, 0.262, 0.232, silk, depth=0.86, mat=Cloth)
  for side in [-1.0, 1.0] {
    let x = side * 0.374
    for i in 0..<3 {
      let off = i.to_double() * 0.067
      let pos = v(x - side * off * 0.32, 1.317 + off, 0)
      let w = 0.184 - off * 0.36
      s.tube(
        pos,
        pos.add(v(0, 0.093, 0)),
        w,
        w * 0.78,
        steel,
        depth=1.12,
        mat=Metal,
      )
      s.tube(
        pos,
        pos.add(v(0, 0.017, 0)),
        w + 0.01,
        w + 0.008,
        trim,
        depth=1.12,
        mat=Metal,
      )
    }
    s.tube(
      v(x, 1.535, 0),
      v(x + side * 0.047, 1.615, 0),
      0.131,
      0.033,
      steel,
      mat=Metal,
    )
    s.tube(
      v(side * 0.19, 1.49, -0.156),
      v(0, 1.25, -0.218),
      0.031,
      0.014,
      trim,
      mat=Metal,
    )
    s.tube(
      v(x * 0.59, 0.96, 0),
      v(x * 0.86, 0.64, 0),
      0.077,
      0.089,
      steel,
      depth=1.66,
      mat=Metal,
    )
  }
  // Visor, brow, neck guard and fluted crest.
  s.band(1.57, 0.16, 0.149, 0.177, Iron, depth=1.19)
  s.band(1.722, 0.062, 0.18, 0.179, 0x171928, depth=1.18)
  s.band(1.775, 0.111, 0.19, 0.135, steel, depth=1.14)
  s.band(1.886, 0.057, 0.135, 0.026, steel, depth=1.14)
  s.band(1.771, 0.026, 0.197, 0.193, trim, depth=1.14)
  s.box(
    v(0, 1.749, -0.204),
    0.221,
    0.019,
    0.014,
    if boss {
      0xff6327
    } else {
      0xbffaff
    },
    mat=Light,
  )
  s.tube(v(0, 1.613, -0.205), v(0, 1.84, -0.203), 0.017, 0.036, trim, mat=Metal)
  for i in 0..<12 {
    let d = @sim.facing(i.to_double() * @math.PI / 6)
    s.tube(
      d.scale(0.191).add(v(0, 1.709, 0)),
      d.scale(0.202).add(v(0, 1.803, 0)),
      0.013,
      0.009,
      steel,
      mat=Metal,
    )
    s.tube(
      d.scale(0.194).add(v(0, 1.79, 0)),
      v(0, 1.958, 0),
      0.009,
      0.006,
      trim,
      mat=Metal,
    )
  }
  if boss {
    for side in [-1.0, 1.0] {
      let mut p = v(0.13 * side, 1.78, 0)
      for
        q in [
          v(0.4 * side, 1.99, 0.04),
          v(0.52 * side, 2.26, 0.085),
          v(0.44 * side, 2.51, 0.09),
        ] {
        s.tube(p, q, 0.065, 0.029, trim, mat=Metal)
        s.tube(
          q,
          q.add(v(-side * 0.11, 0.23, -0.07)),
          0.034,
          0,
          trim,
          mat=Metal,
        )
        p = q
      }
      for i in 0..<5 {
        let x = 0.26 + i.to_double() * 0.066
        s.tube(
          v(x * side, 1.39, 0),
          v(x * 1.4 * side, 1.64 + x * 0.31, 0.12),
          0.097,
          0,
          trim,
          mat=Metal,
        )
      }
    }
    s.tube(v(0, 1.52, 0), v(0, 2.28, 0), 0.081, 0, trim, mat=Metal)
    s.tube(
      v(0, 1.28, -0.24),
      v(0, 1.425, -0.293),
      0.021,
      0.068,
      0xff7224,
      mat=Light,
    )
    for j in 0..<14 {
      let d = @sim.facing(j.to_double() * @math.PI / 7)
      let q = v(d.x * 0.373, 0.354 + noise(j) * 0.21, d.z * 0.291)
      let belt = v(d.x * 0.246, 0.934, d.z * 0.207)
      s.tube(
        q,
        belt,
        0.093,
        0.072,
        if j % 2 == 0 {
          0x122a3b
        } else {
          0x1d3947
        },
        mat=Cloth,
        sides=5,
      )
      s.tube(q, q.lerp(belt, 0.055), 0.098, 0.093, trim, mat=Metal, sides=5)
    }
  } else {
    for i in 0..<9 {
      let t = i.to_double() / 9
      let p = v(0, 1.925, 0)
      let mid = v(0.019 * t, 2.171 - 0.122 * t, 0.12 + 0.084 * t)
      s.tube(p, mid, 0.044, 0.061, silk, mat=Cloth)
      s.tube(
        mid,
        v(0.026, 1.769 + t * 0.21, 0.46 + t * 0.052),
        0.06,
        0,
        0xdf3034,
        mat=Cloth,
      )
    }
  }
  s.finish()
}

///|
fn cape(boss : Bool) -> @mesh3d.Mesh3D {
  let s = sculpt()
  let length = if boss { 1.52 } else { 1.12 }
  fn fold(x : Double, t : Double, layer : Double) -> Vec3 {
    v(
      x * (0.303 + 0.229 * t),
      1.55 - length * t,
      0.299 +
      0.261 * t +
      0.032 * @math.cos(x * 14 + t * 1.3) -
      0.101 * x * x +
      layer,
    )
  }
  for j in 0..<32 {
    let x = j.to_double() / 16 - 1
    let y = x + 0.0625
    let cloth = if boss {
      0x164453
    } else if j % 4 == 1 {
      0xb5222a
    } else {
      0xc42b2e
    }
    for i in 0..<12 {
      let t = i.to_double() / 12
      let u = t + 1.0 / 12
      let a = if i == 11 { u + noise(j) * 0.127 } else { u }
      let b = if i == 11 { u + noise(j + 1) * 0.127 } else { u }
      let c = if i == 10 || j == 1 || j == 30 { 0xdb9140 } else { cloth }
      s.quad(
        fold(x, t, 0),
        fold(x, a, 0),
        fold(y, b, 0),
        fold(y, t, 0),
        c,
        mat=Mantle,
      )
    }
  }
  // Embroidered split sun.
  for i in 0..<48 {
    let a = i.to_double() * @math.PI / 24
    let b = a + @math.PI / 24
    fn mark(t : Double, r : Double) -> Vec3 {
      fold(@math.cos(t) * r, 0.335 + @math.sin(t) * r * 0.29, 0.014)
    }
    s.quad(
      mark(b, 0.341),
      mark(b, 0.39),
      mark(a, 0.39),
      mark(a, 0.341),
      Gold,
      mat=Mantle,
    )
    if i % 3 == 0 {
      s.tri(
        mark(b, 0.4),
        mark(a + 0.065, if i % 6 == 0 { 0.71 } else { 0.53 }),
        mark(a, 0.4),
        Gold,
        mat=Mantle,
      )
    }
  }
  s.quad(
    fold(0, 0.14, 0.02),
    fold(-0.105, 0.34, 0.02),
    fold(0, 0.81, 0.02),
    fold(0.105, 0.34, 0.02),
    Gold,
    mat=Mantle,
  )
  s.finish()
}

///|
fn aegis() -> @mesh3d.Mesh3D {
  let s = sculpt()
  let o = v(0, 0, 0)
  s.tube(o, v(0, 0, -0.127), 0.421, 0.12, Iron, mat=Metal, sides=24)
  s.tube(v(0, 0, 0.026), o, 0.432, 0.43, Gold, mat=Metal, sides=24)
  // A raised inner rim and straps make the roll of the wrist visible from behind.
  s.tube(
    v(0, 0, 0.025),
    v(0, 0, 0.041),
    0.403,
    0.388,
    Iron,
    mat=Metal,
    sides=24,
  )
  for side in [-1.0, 1.0] {
    s.box(v(side * 0.16, 0, 0.05), 0.059, 0.64, 0.024, Hide, mat=Cloth)
    for y in [-0.29, 0.29] {
      s.tube(
        v(side * 0.16, y, 0.06),
        v(side * 0.16, y, 0.085),
        0.036,
        0.02,
        Gold,
        mat=Metal,
      )
    }
  }
  s.tube(v(0, 0, -0.127), v(0, 0, -0.209), 0.113, 0.023, Gold, mat=Metal)
  for i in 0..<16 {
    let a = i.to_double() * @math.PI / 8
    s.tube(
      v(0, 0, -0.133),
      v(@math.sin(a) * 0.392, @math.cos(a) * 0.392, -0.026),
      0.019,
      0.006,
      Gold,
      mat=Metal,
    )
  }
  s.finish()
}

///|
/// Blade extends along local -Z, with the grip centered at the origin.
fn blade() -> @mesh3d.Mesh3D {
  let s = sculpt()
  s.tube(v(0, 0, 0.328), v(0, 0, -0.165), 0.032, 0.036, Hide, mat=Cloth)
  s.tube(v(0, 0, 0.38), v(0, 0, 0.272), 0.022, 0.064, Gold, mat=Metal)
  for side in [-1.0, 1.0] {
    let end = v(side * 0.214, 0, -0.21)
    s.tube(v(0, 0, -0.158), end, 0.044, 0.021, Gold, mat=Metal)
    s.tube(end, end.add(v(0, 0, -0.089)), 0.034, 0, Gold, mat=Metal)
    for top in [-1.0, 1.0] {
      let edge = v(side * 0.084, 0, -0.184)
      let mid = v(0, top * 0.032, -0.181)
      let far = v(side * 0.046, 0, -1.37)
      let ridge = v(0, top * 0.018, -1.38)
      if side * top > 0 {
        s.quad(edge, mid, ridge, far, 0xd6e3eb, mat=Metal)
        s.tri(far, ridge, v(0, 0, -1.662), 0xffedc5, mat=Metal)
      } else {
        s.quad(mid, edge, far, ridge, 0x9baec7, mat=Metal)
        s.tri(ridge, far, v(0, 0, -1.662), 0xffedc5, mat=Metal)
      }
    }
  }
  s.tube(v(0, 0, -0.146), v(0, 0, -0.449), 0.067, 0.018, Gold, mat=Metal)
  s.finish()
}
