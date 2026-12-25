///|
/// A corner of a triangle: clip position, world position and normal.
priv struct Corner {
  x : Double
  y : Double
  z : Double
  w : Double
  world : @math3d.Vec3
  normal : @math3d.Vec3
}

///|
fn Corner::toward(self : Corner, other : Corner, t : Double) -> Corner {
  let mix = (a : Double, b : Double) => a + (b - a) * t
  {
    x: mix(self.x, other.x),
    y: mix(self.y, other.y),
    z: mix(self.z, other.z),
    w: mix(self.w, other.w),
    world: self.world.lerp(other.world, t),
    normal: self.normal.lerp(other.normal, t),
  }
}

///|
/// The part of a triangle in front of the camera. Dividing by a `w` near zero
/// or below would fold the rest over the picture.
fn clip_near(triangle : Array[Corner]) -> Array[Corner] {
  let kept : Array[Corner] = []
  for i, corner in triangle {
    let next = triangle[(i + 1) % triangle.length()]
    if corner.z >= 0.0 {
      kept.push(corner)
    }
    if (corner.z >= 0.0) != (next.z >= 0.0) {
      kept.push(corner.toward(next, corner.z / (corner.z - next.z)))
    }
  }
  kept
}

///|
/// A depth buffer, and the walk over the pixels a triangle covers.
priv struct Raster {
  width : Int32
  height : Int32
  depth : FixedArray[Double]
}

///|
fn Raster::new(width : Int32, height : Int32) -> Raster {
  { width, height, depth: FixedArray::make(width * height, 1.0), }
}

///|
/// Visit each pixel where this triangle is nearest so far, with the weights of
/// its corners. Faces turned away are skipped, as on the GPU.
fn Raster::fill(
  self : Raster,
  a : Corner,
  b : Corner,
  c : Corner,
  keep_depth : Bool,
  paint : (Int32, Double, Double, Double) -> Unit,
) -> Unit {
  let (width, height) = (self.width.to_double(), self.height.to_double())
  let column = (corner : Corner) => (corner.x / corner.w + 1.0) / 2.0 * width
  let row = (corner : Corner) => (1.0 - corner.y / corner.w) / 2.0 * height
  let (ax, ay, az) = (column(a), row(a), a.z / a.w)
  let (bx, by, bz) = (column(b), row(b), b.z / b.w)
  let (cx, cy, cz) = (column(c), row(c), c.z / c.w)
  // Rows grow downward, so a counterclockwise face has a negative area here.
  let area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
  if area >= -1.0e-9 {
    return
  }
  let left = ax.min(bx).min(cx).floor().max(0.0).to_int()
  let right = ax.max(bx).max(cx).ceil().min(width).to_int()
  let top = ay.min(by).min(cy).floor().max(0.0).to_int()
  let bottom = ay.max(by).max(cy).ceil().min(height).to_int()
  for y in top..<bottom {
    let py = y.to_double() + 0.5
    for x in left..<right {
      let px = x.to_double() + 0.5
      let u = ((bx - px) * (cy - py) - (by - py) * (cx - px)) / area
      let v = ((cx - px) * (ay - py) - (cy - py) * (ax - px)) / area
      let t = 1.0 - u - v
      if u < 0.0 || v < 0.0 || t < 0.0 {
        continue
      }
      let depth = u * az + v * bz + t * cz
      let index = y * self.width + x
      if depth > 1.0 || depth >= self.depth[index] {
        continue
      }
      if keep_depth {
        self.depth[index] = depth
      }
      // Undo the perspective divide.
      let (p, q, r) = (u / a.w, v / b.w, t / c.w)
      let sum = p + q + r
      paint(index, p / sum, q / sum, r / sum)
    }
  }
}

///|
fn Item::triangles(
  self : Item,
  matrix : @math3d.Mat4,
  visit : (Corner, Corner, Corner) -> Unit,
) -> Unit {
  let data = self.mesh.vertex_data
  let corners = Array::makei(data.length() / 8, i => {
    let at = i * 8
    let world = self.model.mul_vec4(
      @math3d.Vec4::new(data[at], data[at + 1], data[at + 2], 1.0),
    )
    let clip = matrix.mul_vec4(world)
    let normal = self.normal.mul_vec4(
      @math3d.Vec4::new(data[at + 3], data[at + 4], data[at + 5], 0.0),
    )
    {
      x: clip.x,
      y: clip.y,
      z: clip.z,
      w: clip.w,
      world: world.to_vec3(),
      normal: normal.to_vec3(),
    }
  })
  let indices = self.mesh.indices
  for i = 0; i + 2 < indices.length(); i = i + 3 {
    let kept = clip_near([
      corners[indices[i]],
      corners[indices[i + 1]],
      corners[indices[i + 2]],
    ])
    for j in 1..<(kept.length() - 1) {
      visit(kept[0], kept[j], kept[j + 1])
    }
  }
}

///|
/// Whether the sun reaches a point, from 0 to 1.
fn sunlit(
  shadow : Raster,
  sun_matrix : @math3d.Mat4,
  world : @math3d.Vec3,
  facing : Double,
) -> Double {
  let bias = shadow_bias * (1.0 + shadow_slope * (1.0 - facing))
  let at = sun_matrix.mul_vec4(@math3d.Vec4::from_vec3(world, 1.0))
  let x = ((at.x + 1.0) / 2.0 * shadow.width.to_double()).floor().to_int()
  let y = ((1.0 - at.y) / 2.0 * shadow.height.to_double()).floor().to_int()
  if x < 1 || y < 1 || x >= shadow.width - 1 || y >= shadow.height - 1 {
    return 1.0
  }
  let mut lit = 0
  for dy in -1..<=1 {
    for dx in -1..<=1 {
      if at.z - bias <= shadow.depth[(y + dy) * shadow.width + x + dx] {
        lit += 1
      }
    }
  }
  lit.to_double() / 9.0
}

///|
/// Show the solids without a GPU, as the picture the canvas shows. They are
/// painted when somebody looks.
fn Stage::preview(self : Stage, items : Array[Item]) -> Unit {
  register_preview(
    picture_id,
    self.view.width.to_int(),
    self.view.height.to_int(),
    () => Bytes::from_array(self.paint(items).map(value => value.to_byte())),
  )
}

///|
/// Red, green, blue and alpha of every pixel, 0 to 255.
fn Stage::paint(self : Stage, items : Array[Item]) -> Array[Int32] {
  let sun_matrix = self.sun_matrix()
  let shadow = Raster::new(1024, 1024)
  for item in items {
    if item.alpha >= 1.0 && !item.glow {
      item.triangles(sun_matrix, (a, b, c) => {
        shadow.fill(a, b, c, true, (_, _, _, _) => ())
      })
    }
  }
  let (width, height) = (self.view.width.to_int(), self.view.height.to_int())
  let raster = Raster::new(width, height)
  let pixels = Array::make(width * height * 4, 255)
  for i in 0..<(width * height) {
    pixels[i * 4] = (self.sky >> 16) & 255
    pixels[i * 4 + 1] = (self.sky >> 8) & 255
    pixels[i * 4 + 2] = self.sky & 255
  }
  for item in items {
    item.triangles(self.view.matrix, (a, b, c) => {
      raster.fill(a, b, c, item.alpha >= 1.0, (index, u, v, t) => {
        let mix = (
          pick : (@math3d.Vec3) -> Double,
          of : (Corner) -> @math3d.Vec3,
        ) => pick(of(a)) * u + pick(of(b)) * v + pick(of(c)) * t
        let blend = (of : (Corner) -> @math3d.Vec3) => {
          vec(mix(p => p.x, of), mix(p => p.y, of), mix(p => p.z, of))
        }
        let light = if item.glow {
          1.0
        } else {
          let normal = blend(corner => corner.normal).normalize()
          let facing = -normal.dot(self.sun)
          let ambient = ambient_below +
            (ambient_above - ambient_below) * (normal.y * 0.5 + 0.5)
          if facing > 0.0 {
            let world = blend(corner => corner.world)
            ambient +
            sun_strength * facing * sunlit(shadow, sun_matrix, world, facing)
          } else {
            ambient
          }
        }
        let channels = [item.red, item.green, item.blue]
        for channel, value in channels {
          let at = index * 4 + channel
          let shown = (value * light).min(1.0) * 255.0
          pixels[at] = (shown * item.alpha +
            pixels[at].to_double() * (1.0 - item.alpha))
            .round()
            .to_int()
        }
      })
    })
  }
  pixels
}
