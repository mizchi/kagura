///|
/// Checks of commands that bring their own shader: 3D meshes and passes over
/// textures. Expected colors are written out, as there is no second renderer.

///|
/// Takes positions as they are, with the depth in z. Uniforms: color, then an
/// offset per instance.
let mesh_source : String =
  #|struct Uniforms {
  #|  color: vec4<f32>,
  #|  step: vec4<f32>,
  #|}
  #|struct Input {
  #|  @location(0) position: vec3<f32>,
  #|  @location(1) normal: vec3<f32>,
  #|  @location(2) uv: vec2<f32>,
  #|}
  #|@group(0) @binding(0) var<uniform> uniforms: Uniforms;
  #|@vertex fn vs_main(
  #|  in: Input,
  #|  @builtin(instance_index) index: u32,
  #|) -> @builtin(position) vec4<f32> {
  #|  return vec4<f32>(in.position + uniforms.step.xyz * f32(index), 1.0);
  #|}
  #|@fragment fn fs_main() -> @location(0) vec4<f32> {
  #|  return uniforms.color;
  #|}

///|
/// Adds two textures, each with its own sampler.
let textured_source : String =
  #|struct Uniforms { tint: vec4<f32> }
  #|struct Output {
  #|  @builtin(position) position: vec4<f32>,
  #|  @location(0) uv: vec2<f32>,
  #|}
  #|@group(0) @binding(0) var<uniform> uniforms: Uniforms;
  #|@group(0) @binding(1) var first: texture_2d<f32>;
  #|@group(0) @binding(2) var first_sampler: sampler;
  #|@group(0) @binding(3) var second: texture_2d<f32>;
  #|@group(0) @binding(4) var second_sampler: sampler;
  #|@vertex fn vs_main(
  #|  @location(0) position: vec2<f32>,
  #|  @location(1) uv: vec2<f32>,
  #|) -> Output {
  #|  return Output(vec4<f32>(position, 0.0, 1.0), uv);
  #|}
  #|@fragment fn fs_main(in: Output) -> @location(0) vec4<f32> {
  #|  let sum = textureSample(first, first_sampler, in.uv) +
  #|    textureSample(second, second_sampler, in.uv);
  #|  return vec4<f32>(sum.rgb, 1.0) * uniforms.tint;
  #|}

///|
fn float_bits(values : Array[Double]) -> Array[Int32] {
  values.map(value => Float::from_double(value).reinterpret_as_int())
}

///|
/// A rectangle over the grid at one depth, for the indices `front` or `back`.
fn mesh_vertices(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  z : Double,
) -> Array[Double] {
  let left = x / grid_width.to_double() * 2.0 - 1.0
  let right = (x + w) / grid_width.to_double() * 2.0 - 1.0
  let top = 1.0 - y / grid_height.to_double() * 2.0
  let bottom = 1.0 - (y + h) / grid_height.to_double() * 2.0
  [
    left, top, z, 0.0, 0.0, 1.0, 0.0, 0.0, right, top, z, 0.0, 0.0, 1.0, 1.0, 0.0,
    right, bottom, z, 0.0, 0.0, 1.0, 1.0, 1.0, left, bottom, z, 0.0, 0.0, 1.0, 0.0,
    1.0,
  ]
}

///|
let front : Array[Int32] = [0, 2, 1, 0, 3, 2]

///|
let back : Array[Int32] = [0, 1, 2, 0, 2, 3]

///|
let screen : @gfx.ImageHandle = @gfx.new_image_handle(
  0, grid_width, grid_height,
)

///|
fn mesh(
  vertices : Array[Double],
  indices : Array[Int32],
  color : Array[Double],
  target~ : @gfx.ImageHandle = screen,
  step~ : Array[Double] = [0.0, 0.0, 0.0, 0.0],
  instances~ : Int32 = 1,
  source~ : String = mesh_source,
  shader~ : Int32 = 200,
) -> @gfx.DrawTrianglesCommand {
  @gfx.new_draw_triangles_command(
    target,
    @gfx.new_shader_handle(shader, source),
    [],
    0,
    0,
    0,
    Copy,
    vertices,
    indices,
    [],
    float_bits(color + step),
    instance_count=instances,
    vertex_stride_hint=8,
  )
}

///|
/// A rectangle that shows the sum of two images.
fn textured(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  images : Array[Int32],
) -> @gfx.DrawTrianglesCommand {
  let flat = quad(x, y, w, h, white)
  @gfx.new_draw_triangles_command(
    screen,
    @gfx.new_shader_handle(201, textured_source),
    [],
    0,
    0,
    0,
    Copy,
    flat.vertex_data,
    flat.indices,
    images,
    float_bits([1.0, 1.0, 1.0, 1.0]),
    vertex_stride_hint=4,
  )
}

///|
/// The pixel at a point of the grid, within a step of rounding.
fn expect_color(x : Int32, y : Int32, expected : Array[Int32]) -> Unit raise {
  let (width, height) = frame_size.val
  let pixel = @wgpu_native.runtime_read_pixels(
    x * width / grid_width,
    y * height / grid_height,
    1,
    1,
  )
  guard pixel is Some(actual) else { fail("the frame could not be read") }
  for channel in 0..<4 {
    if (actual[channel] - expected[channel]).abs() > 1 {
      let actual = actual.map(v => v.to_string()).join(",")
      let expected = expected.map(v => v.to_string()).join(",")
      fail("\{x},\{y} is \{actual}, expected \{expected}")
    }
  }
}

///|
let red : Array[Double] = [1.0, 0.0, 0.0, 1.0]

///|
let green : Array[Double] = [0.0, 1.0, 0.0, 1.0]

///|
let blue : Array[Double] = [0.0, 0.0, 1.0, 1.0]

///|
let background : Array[Int32] = [51, 102, 153, 255]

///|
/// The nearer mesh wins whatever the order, also after 2D was drawn in between.
/// A face that points away is not drawn, and 2D ignores depth.
fn check_depth_and_culling() -> Unit raise {
  let near = mesh_vertices(20.0, 20.0, 100.0, 100.0, 0.2)
  let far = mesh_vertices(60.0, 60.0, 100.0, 100.0, 0.8)
  let commands = [
    mesh(near, front, red),
    quad(200.0, 20.0, 20.0, 20.0, [255, 255, 0, 255]),
    mesh(far, front, green),
    mesh(mesh_vertices(240.0, 20.0, 60.0, 60.0, 0.1), back, blue),
    quad(30.0, 30.0, 20.0, 20.0, white),
  ]
  // Twice, as depth must not stay from the last frame.
  for _ in 0..<2 {
    render(commands)
    expect_color(90, 90, [255, 0, 0, 255])
    expect_color(140, 140, [0, 255, 0, 255])
    expect_color(210, 30, [255, 255, 0, 255])
    expect_color(270, 50, background)
    expect_color(40, 40, [255, 255, 255, 255])
  }
}

///|
/// Textures are bound in the order of their bindings; one that is missing is
/// white.
fn check_mesh_textures() -> Unit raise {
  @wgpu_native.runtime_register_source_image_rgba8(60, 1, 1, [100, 0, 0, 255])
  @wgpu_native.runtime_register_source_image_rgba8(61, 2, 1, [
    0, 50, 0, 255, 0, 0, 80, 255,
  ])
  render([
    textured(20.0, 20.0, 80.0, 80.0, [60, 61]),
    textured(120.0, 20.0, 80.0, 80.0, [60]),
  ])
  // Images keep hard pixels: no mix of the two texels near their border.
  expect_color(55, 60, [100, 50, 0, 255])
  expect_color(65, 60, [100, 0, 80, 255])
  expect_color(160, 60, [255, 255, 255, 255])
}

///|
/// Draw into a texture, then show it with the 2D shader and with another one.
/// Its other size, own depth and clear color must not touch the frame.
fn check_render_target() -> Unit raise {
  for size in [64, 128] {
    let target = @gfx.new_image_handle(70, size, size)
    let all = (0.0, 0.0, grid_width.to_double(), grid_height.to_double())
    let (x, y, w, h) = all
    render([
      mesh(mesh_vertices(x, y, w / 2.0, h, 0.5), front, red, target~),
      mesh(mesh_vertices(x, y, w / 2.0, h, 0.9), front, green, target~),
      mesh(mesh_vertices(0.0, 200.0, 320.0, 40.0, 0.9), front, blue),
      quad(20.0, 20.0, 100.0, 100.0, white, image=70),
      textured(140.0, 20.0, 100.0, 100.0, [70, 70]),
    ])
    expect_color(40, 60, [255, 0, 0, 255])
    expect_color(100, 60, background)
    expect_color(160, 60, [255, 0, 0, 255])
    expect_color(220, 60, [102, 204, 255, 255])
    expect_color(280, 60, background)
    expect_color(160, 220, [0, 0, 255, 255])
  }
}

///|
fn check_instances() -> Unit raise {
  render([
    mesh(
      mesh_vertices(20.0, 20.0, 40.0, 40.0, 0.5),
      front,
      green,
      step=[0.5, 0.0, 0.0, 0.0],
      instances=3,
    ),
    mesh(mesh_vertices(20.0, 120.0, 40.0, 40.0, 0.5), front, red),
  ])
  for x in [40, 120, 200] {
    expect_color(x, 40, [0, 255, 0, 255])
  }
  expect_color(280, 40, background)
  expect_color(40, 140, [255, 0, 0, 255])
  expect_color(120, 140, background)
}

///|
/// A registered mesh is drawn like any other, next to one that is not.
fn check_static_mesh() -> Unit raise {
  let vertices = mesh_vertices(20.0, 20.0, 40.0, 40.0, 0.5)
  @wgpu_native.runtime_register_static_geometry(vertices, front)
  for _ in 0..<2 {
    render([
      mesh(vertices, front, red),
      mesh(mesh_vertices(120.0, 20.0, 40.0, 40.0, 0.5), front, green),
    ])
    expect_color(40, 40, [255, 0, 0, 255])
    expect_color(140, 40, [0, 255, 0, 255])
  }
  // Only the static mesh: nothing else to send.
  render([mesh(vertices, front, blue)])
  expect_color(40, 40, [0, 0, 255, 255])
}

///|
/// A shader that does not compile leaves its command out and counts it. The
/// rest of the frame is drawn.
fn check_broken_shader() -> Unit raise {
  let before = @native_hooks.skipped_draw_command_count()
  let vertices = mesh_vertices(20.0, 20.0, 40.0, 40.0, 0.5)
  let source = mesh_source.replace(old="uniforms.color", new="uniforms.colour")
  for _ in 0..<2 {
    render([
      mesh(vertices, front, red, source~, shader=202),
      mesh(mesh_vertices(120.0, 20.0, 40.0, 40.0, 0.5), front, green),
    ])
    expect_color(40, 40, background)
    expect_color(140, 40, [0, 255, 0, 255])
  }
  assert_eq(@native_hooks.skipped_draw_command_count(), before + 2)
}
