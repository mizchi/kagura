///|
/// Surround the fighting ring with repeating, non-colliding architecture.
/// Towers, lancet windows, leaf banks and masonry share static GPU geometry.
const Ashlar = 0x646474

///|
const Trim = 0x99918b

///|
const Brass = 0xd69b47

///|
fn lancet(
  s : Sculpt,
  x : Double,
  y : Double,
  z : Double,
  w : Double,
  h : Double,
  r : Double,
  color : Int32,
) -> Unit {
  for side in [-1.0, 1.0] {
    let mut last = v(x + side * w, y, z)
    for i in 1..<=10 {
      let t = i.to_double() / 10
      let next = v(x + side * w * (1.0 - t * t), y + h * t, z)
      s.tube(last, next, r, r, color, sides=6, caps=false)
      last = next
    }
  }
}

///|
fn arcade() -> @mesh3d.Mesh3D {
  let s = sculpt()
  for side in [-1.0, 1.0] {
    let x = side * 3.18
    for j in 0..<12 {
      let y = j.to_double() * 0.55
      s.tube(v(x, y, 0), v(x, y + 0.544, 0), 0.52, 0.52, Ashlar)
    }
    for dx in [-0.34, 0.34] {
      s.tube(v(x + dx, 0, 0.33), v(x + dx, 6.9, 0.33), 0.17, 0.148, Trim)
    }
    for y in [0.0, 0.42, 1.4, 5.94, 6.27, 6.52] {
      s.box(v(x, y, 0), 1.43, 0.17, 1.42, Trim)
    }
    s.box(v(x, 0.74, 0), 1.26, 1.38, 1.26, Ashlar)
    s.tube(v(x, 6.6, 0), v(x, 10.2, 0), 0.52, 0.26, Ashlar)
    s.tube(v(x, 10.2, 0), v(x, 13.9, 0), 0.33, 0, Trim)
    lancet(s, side * 1.4, 6.41, 0, 1.38, 2.84, 0.13, Trim)
    s.tube(v(x, 2, 0.7), v(x, 3.66, 0.7), 0.07, 0.1, Brass, mat=Metal)
    s.tube(v(x, 3.56, 0.7), v(x, 4.22, 0.7), 0.145, 0, 0xffbf5a, mat=Light)
  }
  s.tube(v(0, 0, 0), v(0, 6.48, 0), 0.15, 0.1, Trim)
  lancet(s, 0, 6.46, 0, 3.21, 5.26, 0.42, Ashlar)
  lancet(s, 0, 6.46, 0.33, 3.21, 5.42, 0.115, Trim)
  for i in 0..<32 {
    let a = i.to_double() * @math.PI / 16
    let b = a + @math.PI / 16
    s.tube(
      v(@math.cos(a) * 0.95, 9.46 + @math.sin(a) * 0.95, 0),
      v(@math.cos(b) * 0.95, 9.46 + @math.sin(b) * 0.95, 0),
      0.092,
      0.092,
      Trim,
      sides=5,
      caps=false,
    )
  }
  s.finish()
}

///|
fn spire() -> @mesh3d.Mesh3D {
  let s = sculpt()
  s.band(-9, 23, 2.72, 2.36, 0x4a495c, mat=Stone, sides=8)
  for y in [4.0, 8.0, 13.0, 13.5, 14.0] {
    s.band(y, 0.33, 2.62, 2.86, Ashlar, mat=Stone, sides=8)
  }
  s.band(14, 11, 2.49, 0, 0x3a3a4b, mat=Stone, sides=8)
  for i in 0..<8 {
    let a = i.to_double() * @math.PI / 4
    let p = v(2.42 * @math.sin(a), 0, 2.42 * @math.cos(a))
    s.tube(p, p.add(v(0, 14, 0)), 0.32, 0.28, Trim)
    s.tube(p.add(v(0, 14, 0)), p.add(v(0, 18, 0)), 0.46, 0, Ashlar)
    for y in [5.0, 9.0] {
      let t = a + 0.39
      let q = v(2.43 * @math.sin(t), y, 2.43 * @math.cos(t))
      s.tube(q, q.add(v(0, 2.94, 0)), 0.202, 0.07, 0xffbb63, mat=Light)
    }
  }
  s.finish()
}

///|
fn bough(
  s : Sculpt,
  p : Vec3,
  d : Vec3,
  r : Double,
  level : Int32,
  seed : Int32,
) -> Unit {
  let tip = p.add(d)
  s.tube(p, tip, r, r * 0.58, 0x352e36, sides=5, caps=false)
  if level == 0 {
    for i in 0..<8 {
      let a = seed * 13 + i
      let q = tip.add(
        v(noise(a) - 0.5, noise(a * 3) - 0.45, noise(a * 7) - 0.5),
      )
      s.tri(
        q,
        q.add(v(-0.21, 0.14, 0.13)),
        q.add(v(0.24, 0.15, 0)),
        0xe48b2d,
        mat=Leaf,
      )
    }
    return
  }
  for i in 0..<3 {
    let n = seed * 3 + i
    let t = noise(n) * 6.28
    let size = d.length() * 0.62
    bough(
      s,
      tip,
      d
      .scale(0.35)
      .add(
        v(@math.cos(t), noise(n * 13) * 1.5 - 0.23, @math.sin(t)).scale(size),
      ),
      r * 0.56,
      level - 1,
      n,
    )
  }
}

///|
fn thorn() -> @mesh3d.Mesh3D {
  let s = sculpt()
  bough(s, v(0, -1, 0), v(0.25, 3.48, -0.22), 0.61, 5, 31)
  s.finish()
}

///|
fn meadow() -> @mesh3d.Mesh3D {
  let s = sculpt()
  for i in 1..<=510 {
    let p = v(noise(i) * 4 - 2, -0.035, noise(i + 576) * 2 - 1)
    let h = 0.09 + noise(i + 1020) * 0.37
    let c = [0xe9bc68, 0xd88439, 0xa36832, 0x817341, 0xffcb75][i % 5]
    for j in 0..<3 {
      let a = j.to_double() * 2.09 + h * 6
      let q = p.add(v(@math.sin(a) * h * 0.52, h, @math.cos(a) * h * 0.52))
      let edge = p.add(v(0.044 * @math.sin(a), 0, 0.044 * @math.cos(a)))
      s.tri(p, edge, q, c, mat=Leaf)
      s.tri(p, q, edge, c, mat=Leaf)
      if j == 0 && i % 4 == 0 {
        s.tube(
          q,
          q.add(v(0, 0.064, 0)),
          0.038,
          0.081,
          0xfa5b2e,
          sides=4,
          mat=Leaf,
        )
      }
    }
  }
  s.finish()
}

///|
fn foundation() -> @mesh3d.Mesh3D {
  let s = sculpt()
  s.band(-0.6, 0.594, 35, 35, 0x928986, mat=Ground, sides=72)
  for i in 0..<108 {
    let a = i.to_double() * @math.PI / 54
    let u = v(@math.sin(a), 0, @math.cos(a))
    let h = noise(i) * 0.51
    s.tube(
      u.scale(12.87),
      u.scale(12.87).add(v(0, h + 0.29, 0)),
      0.52,
      0.48,
      Ashlar,
      sides=6,
    )
    if i % 9 == 0 {
      let p = u.scale(13.1)
      s.tube(p, p.add(v(0, 1.22, 0)), 0.38, 0.22, 0x655243)
      s.tube(
        p.add(v(0, 1.12, 0)),
        p.add(v(0, 1.54, 0)),
        0.22,
        0.59,
        Brass,
        mat=Metal,
      )
      s.tube(p.add(v(0, 1.54, 0)), p.add(v(0, 1.62, 0)), 0.59, 0.54, 0x342b33)
      for j in 0..<15 {
        let q = p.add(@sim.facing(j.to_double() * 2.4).scale(noise(j) * 0.33))
        let h = 0.39 + 0.76 * noise(j + 72)
        s.tube(
          q.add(v(0, 1.60, 0)),
          q.add(v(0, h + 1.6, 0)),
          0.161,
          0,
          0xff9126,
          sides=5,
          mat=Flame,
        )
      }
    }
  }
  for i in 1..<=1300 {
    let r = noise(i + 1).sqrt() * 12
    let p = @sim.facing(noise(i) * 6.28).scale(r)
    s.tri(
      p,
      p.add(v(0.078, 0.011, 0.034)),
      p.add(v(0.032, 0.018, -0.04)),
      if i % 2 == 0 {
        0x89542b
      } else {
        0xde9b46
      },
      mat=Leaf,
    )
  }
  for i in 0..<84 {
    let r = noise(i + 120)
    let p = @sim.facing(i.to_double() * 0.075).scale(69 + r * 30)
    let h = if p.z < 0 && p.x > -5 && p.x < 54 {
      4.5
    } else {
      5 + noise(i) * 29
    }
    s.tube(
      p.add(v(0, -24, 0)),
      p.add(v(r * 17, h, 0)),
      15 + r * 22,
      0,
      0x424359,
      sides=7,
    )
  }
  s.finish()
}

///|
/// The chapel's instances never move, so tools get the list built with them.
/// The foundation is left out: it reaches from the floor to the horizon, and its
/// box would cover everything standing on it.
priv struct Placed {
  name : String
  id : Int32
  mesh : @mesh3d.Mesh3D
  model : Mat4
}

///|
priv struct Scenery {
  batches : Array[Batch]
  placed : Array[Placed]
}

///|
fn scenery() -> Scenery {
  let floor = batch(foundation())
  floor.put(Mat4::identity())
  let arches = batch(arcade())
  let towers = batch(spire())
  let trees = batch(thorn())
  let grass = batch(meadow())
  let placed : Array[Placed] = []
  fn place(name : String, id : Int32, batch : Batch, model : Mat4) -> Unit {
    batch.put(model)
    placed.push({ name, id, mesh: batch.mesh, model, })
  }
  for i in 0..<18 {
    let a = i.to_double() * @math.PI / 9
    let dir = @sim.facing(a)
    if i % 5 != 2 && i % 5 != 4 && i != 1 {
      place(
        "arches",
        i,
        arches,
        world(dir.scale(19.1).add(v(0, -1.75 * noise(i), 0)), a),
      )
    }
    if i % 3 != 0 && i != 1 {
      let x = a + (if i == 2 { 0.28 } else { -0.053 })
      place(
        "trees",
        i,
        trees,
        world(
          @sim.facing(x).scale(17.25),
          a * 5.7,
          scale=0.72 + noise(i + 22) * 0.55,
        ),
      )
    }
    for k in 0..<3 {
      let radius = 11.93 + k.to_double() * 1.57
      grass.put(world(dir.scale(radius), a))
    }
    if i % 3 != 0 {
      grass.put(world(dir.scale(10.72), a, scale=0.45))
    }
  }
  for i in 0..<67 {
    let a = i.to_double() * 2.39996
    let r = noise(i + 72)
    let height = (0.44 + noise(i + 4) * 1.17) *
      (if @math.cos(a - 0.28) > 0.967 { 0.19 } else { 1.0 })
    place(
      "towers",
      i,
      towers,
      world(@sim.facing(a).scale(31 + r * 41), a, scale=height),
    )
  }
  { batches: [floor, arches, towers, trees, grass], placed, }
}
