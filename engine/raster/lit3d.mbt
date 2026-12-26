///|
/// Solids in the picture: the commands of the three plain lit shaders of
/// `@draw3d`, which light a mesh by one direction and an ambient color. Every
/// other 3D shader is skipped, as this cannot run it and would draw something
/// else. Like the GPU backends, it hides what is behind by depth and leaves out
/// faces turned away, unless `set_shader_raster_state` says otherwise.
priv struct Lit {
  mvp : FixedArray[Double]
  /// Three columns of three.
  normal : FixedArray[Double]
  /// Towards the light, of length one.
  toward : FixedArray[Double]
  light : FixedArray[Double]
  ambient : FixedArray[Double]
  base : FixedArray[Double]
  /// The other two take no notice of a texture that a command brings.
  textured : Bool
  cull : @services.CullMode
  depth_compare : @services.DepthCompare
  depth_write : Bool
}

///|
/// The shader and how many dwords its uniforms take.
let lit_shaders : Array[(String, Int32)] = [
  (@draw3d.shader3d_lit_untextured_wgsl(), 56),
  (@draw3d.shader3d_lit_wgsl(), 56),
  (@draw3d.shader3d_lit_colored_wgsl(), 60),
]

///|
/// Position, normal and texture coordinates.
let lit_stride : Int32 = 8

///|
fn lit_of(cmd : @gfx.DrawTrianglesCommand) -> Lit? {
  let dwords = cmd.uniform_dwords
  let known = cmd.vertex_stride_hint == lit_stride &&
    lit_shaders
    .iter()
    .any(shader => shader.1 == dwords.length() && shader.0 == cmd.shader.source)
  guard known else { return None }
  let number = (at : Int32) => @gfx.f32_bits_to_double(dwords[at])
  let read = (at : Int32, count : Int32) => {
    FixedArray::makei(count, i => number(at + i))
  }
  let toward = read(44, 3)
  let length = length3(toward[0], toward[1], toward[2])
  for i in 0..<3 {
    toward[i] = -toward[i] / length
  }
  let (cull, depth_compare, depth_write) = match
    @services.shader_raster_state(cmd.shader.id) {
    Some(set) => (set.cull, set.depth_compare, set.depth_write)
    None => (None, None, None)
  }
  Some({
    cull: cull.unwrap_or(CullBack),
    depth_compare: depth_compare.unwrap_or(Less),
    depth_write: depth_write.unwrap_or(true),
    mvp: read(0, 16),
    // Every column is padded to four.
    normal: FixedArray::makei(9, i => number(32 + i / 3 * 4 + i % 3)),
    toward,
    light: read(48, 3),
    ambient: read(52, 3),
    textured: cmd.shader.source == @draw3d.shader3d_lit_wgsl(),
    base: if dwords.length() == 60 {
      read(56, 4)
    } else {
      [1.0, 1.0, 1.0, 1.0]
    },
  })
}

///|
fn length3(x : Double, y : Double, z : Double) -> Double {
  (x * x + y * y + z * z).sqrt().max(1.0e-12)
}

///|
/// A corner on its way to the screen: x y z w in clip space, the normal in the
/// world, and u v.
type Corner = FixedArray[Double]

///|
fn Lit::corner(self : Lit, data : Array[Double], index : Int32) -> Corner {
  let at = index * lit_stride
  let (x, y, z) = (data[at], data[at + 1], data[at + 2])
  let (nx, ny, nz) = (data[at + 3], data[at + 4], data[at + 5])
  let m = self.mvp
  let n = self.normal
  let clip = (row : Int32) => {
    m[row] * x + m[4 + row] * y + m[8 + row] * z + m[12 + row]
  }
  let turned = (row : Int32) => n[row] * nx + n[3 + row] * ny + n[6 + row] * nz
  let (tx, ty, tz) = (turned(0), turned(1), turned(2))
  let length = length3(tx, ty, tz)
  [
    clip(0),
    clip(1),
    clip(2),
    clip(3),
    tx / length,
    ty / length,
    tz / length,
    data[at + 6],
    data[at + 7],
  ]
}

///|
/// The part of a triangle in front of the camera, which has up to four corners.
/// Dividing by a `w` near zero or below would fold the rest over the picture.
fn clip_near(triangle : Array[Corner]) -> Array[Corner] {
  if triangle.iter().all(corner => corner[2] >= 0.0) {
    return triangle
  }
  let kept : Array[Corner] = []
  for i, corner in triangle {
    let next = triangle[(i + 1) % 3]
    if corner[2] >= 0.0 {
      kept.push(corner)
    }
    if (corner[2] >= 0.0) != (next[2] >= 0.0) {
      let t = corner[2] / (corner[2] - next[2])
      kept.push(
        FixedArray::makei(9, i => corner[i] + (next[i] - corner[i]) * t),
      )
    }
  }
  kept
}

///|
fn RasterTarget::draw_lit_range(
  self : RasterTarget,
  cmd : @gfx.DrawTrianglesCommand,
  start : Int32,
  count : Int32,
  scissor : Scissor,
  lit : Lit,
  texture : RasterTexture?,
  equation : @gfx.BlendEquation,
) -> Int32 {
  if count <= 0 || scissor.x0 >= scissor.x1 || scissor.y0 >= scissor.y1 {
    return 0
  }
  if self.depth.is_empty() {
    self.depth = FixedArray::make(self.width * self.height, 1.0)
  }
  let corners : Array[Corner?] = Array::make(
    cmd.vertex_data.length() / lit_stride,
    None,
  )
  let corner = (index : Int32) => {
    if corners[index] is Some(corner) {
      corner
    } else {
      let corner = lit.corner(cmd.vertex_data, index)
      corners[index] = Some(corner)
      corner
    }
  }
  let end = min_int(cmd.indices.length(), start + count)
  let mut drawn = 0
  for i = max_int(0, start); i + 2 < end; i = i + 3 {
    let (a, b, c) = (cmd.indices[i], cmd.indices[i + 1], cmd.indices[i + 2])
    let inside = (index : Int32) => index >= 0 && index < corners.length()
    guard inside(a) && inside(b) && inside(c) else { continue }
    let kept = clip_near([corner(a), corner(b), corner(c)])
    let mut covered = false
    for j in 1..<(kept.length() - 1) {
      if self.draw_lit_triangle(
          kept[0],
          kept[j],
          kept[j + 1],
          scissor,
          lit,
          texture,
          equation,
        ) {
        covered = true
      }
    }
    if covered {
      drawn += 1
    }
  }
  drawn
}

///|
fn RasterTarget::draw_lit_triangle(
  self : RasterTarget,
  a : Corner,
  c : Corner,
  b : Corner,
  scissor : Scissor,
  lit : Lit,
  texture : RasterTexture?,
  equation : @gfx.BlendEquation,
) -> Bool {
  let w = self.width.to_double()
  let h = self.height.to_double()
  let (ax, ay) = (
    ndc_to_pixel_x(a[0] / a[3], w),
    ndc_to_pixel_y(a[1] / a[3], h),
  )
  let (bx, by) = (
    ndc_to_pixel_x(b[0] / b[3], w),
    ndc_to_pixel_y(b[1] / b[3], h),
  )
  let (cx, cy) = (
    ndc_to_pixel_x(c[0] / c[3], w),
    ndc_to_pixel_y(c[1] / c[3], h),
  )
  // The last two corners changed places above, and rows grow downward: what
  // faces the camera, counterclockwise in the mesh, has a positive area here.
  let area = edge_function(ax, ay, bx, by, cx, cy)
  let shown = match lit.cull {
    CullBack => area > 0.0
    CullFront => area < 0.0
    CullNone => area.abs() > 0.0
  }
  if !shown {
    return false
  }
  // The rest is for a positive area.
  let (area, b, bx, by, c, cx, cy) = if area < 0.0 {
    (-area, c, cx, cy, b, bx, by)
  } else {
    (area, b, bx, by, c, cx, cy)
  }
  let min_x = max_int(scissor.x0, floor_to_int(min3(ax, bx, cx)))
  let max_x = min_int(scissor.x1 - 1, ceil_to_int(max3(ax, bx, cx)))
  let min_y = max_int(scissor.y0, floor_to_int(min3(ay, by, cy)))
  let max_y = min_int(scissor.y1 - 1, ceil_to_int(max3(ay, by, cy)))
  let inclusive0 = is_top_left(bx, by, cx, cy)
  let inclusive1 = is_top_left(cx, cy, ax, ay)
  let inclusive2 = is_top_left(ax, ay, bx, by)
  let (az, bz, cz) = (a[2] / a[3], b[2] / b[3], c[2] / c[3])
  let mut covered = false
  for py in min_y..<=max_y {
    let sample_y = py.to_double() + 0.5
    for px in min_x..<=max_x {
      let sample_x = px.to_double() + 0.5
      let w0 = edge_function(bx, by, cx, cy, sample_x, sample_y)
      let w1 = edge_function(cx, cy, ax, ay, sample_x, sample_y)
      let w2 = edge_function(ax, ay, bx, by, sample_x, sample_y)
      if !edge_contains_sample(w0, inclusive0) ||
        !edge_contains_sample(w1, inclusive1) ||
        !edge_contains_sample(w2, inclusive2) {
        continue
      }
      // Depth is linear on the screen; the rest only before the division by w.
      let depth = (w0 * az + w1 * bz + w2 * cz) / area
      let index = py * self.width + px
      let nearer = match lit.depth_compare {
        Less => depth < self.depth[index]
        LessEqual => depth <= self.depth[index]
        Always => true
      }
      if depth > 1.0 || !nearer {
        continue
      }
      if lit.depth_write {
        self.depth[index] = depth
      }
      covered = true
      let (p, q, r) = (w0 / a[3], w1 / b[3], w2 / c[3])
      let sum = p + q + r
      let mix = (at : Int32) => (p * a[at] + q * b[at] + r * c[at]) / sum
      let (nx, ny, nz) = (mix(4), mix(5), mix(6))
      let facing = (
          nx * lit.toward[0] + ny * lit.toward[1] + nz * lit.toward[2]
        ) /
        length3(nx, ny, nz)
      let facing = facing.max(0.0)
      let (tr, tg, tb, ta) = if lit.textured && texture is Some(_) {
        sample_texture(texture, mix(7), mix(8))
      } else {
        (1.0, 1.0, 1.0, 1.0)
      }
      // What is brighter than white is cut off before it is blended.
      let shade = (color : Double, channel : Int32) => {
        let light = lit.light[channel] * facing + lit.ambient[channel]
        (color * lit.base[channel] * light).min(1.0)
      }
      self.blend_pixel(
        px,
        py,
        shade(tr, 0),
        shade(tg, 1),
        shade(tb, 2),
        ta * lit.base[3],
        equation,
      )
    }
  }
  covered
}
