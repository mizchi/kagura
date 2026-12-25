///|
let solid_shader : Lazy[@gfx.ShaderHandle] = Lazy(() => {
  @gfx.new_shader_handle(7101, solid_wgsl())
})

///|
let depth_shader : Lazy[@gfx.ShaderHandle] = Lazy(() => {
  @gfx.new_shader_handle(
    7102,
    @shadow3d.shader_shadow_depth_wgsl(packed_depth=true),
  )
})

///|
let clear_shader : Lazy[@gfx.ShaderHandle] = Lazy(() => {
  @gfx.new_shader_handle(7103, @shadow3d.shader_shadow_clear_wgsl())
})

///|
let sky_shader : Lazy[@gfx.ShaderHandle] = Lazy(() => {
  @hooks.set_render_target_msaa(picture_id, true)
  @gfx.new_shader_handle(
    7104,
    (
      #|struct Uniforms { color: vec4f };
      #|@group(0) @binding(0) var<uniform> uniforms: Uniforms;
      #|struct VertexInput {
      #|  @location(0) position: vec3<f32>,
      #|  @location(1) normal: vec3<f32>,
      #|  @location(2) uv: vec2<f32>,
      #|};
      #|@vertex fn vs_main(input: VertexInput) -> @builtin(position) vec4f {
      #|  return vec4f(input.position, 1.0);
      #|}
      #|@fragment fn fs_main() -> @location(0) vec4f { return uniforms.color; }
    ),
  )
})

///|
fn bits(value : Double) -> Int32 {
  Float::from_double(value).reinterpret_as_int()
}

///|
fn push_matrix(dwords : Array[Int32], matrix : @math3d.Mat4) -> Unit {
  for value in matrix.elements {
    dwords.push(bits(value))
  }
}

///|
/// A triangle over the whole picture at the far plane.
let sky_triangle : Array[Double] = [
  -1.0, -1.0, 0.999999, 0.0, 0.0, 1.0, 0.0, 0.0, 3.0, -1.0, 0.999999, 0.0, 0.0, 1.0,
  0.0, 0.0, -1.0, 3.0, 0.999999, 0.0, 0.0, 1.0, 0.0, 0.0,
]

///|
fn Stage::gpu_commands(
  self : Stage,
  _ctx : @engine.EngineContext,
  items : Array[Item],
) -> Array[@gfx.DrawTrianglesCommand] {
  let shadow = @gfx.new_image_handle(shadow_id, shadow_size, shadow_size)
  let (width, height) = (self.view.width.to_int(), self.view.height.to_int())
  let picture = @gfx.new_image_handle(picture_id, width, height)
  let sun_matrix = self.sun_matrix()
  let commands = [
    @shadow3d.new_shadow_clear_command(shadow, clear_shader.force()),
  ]
  for item in items {
    @hooks.register_static_geometry(item.mesh.vertex_data, item.mesh.indices)
    if item.alpha >= 1.0 && !item.glow {
      commands.push(
        @shadow3d.new_shadow_depth_command(
          shadow,
          depth_shader.force(),
          item.mesh,
          item.model,
          sun_matrix,
          cache_resources=false,
        ),
      )
    }
  }
  let sky = (shift : Int32) => {
    bits(((self.sky >> shift) & 255).to_double() / 255.0)
  }
  commands.push(
    @gfx.new_draw_triangles_command(
      picture,
      sky_shader.force(),
      [@gfx.new_dst_region(0, 0, width, height, 3)],
      0,
      0,
      0,
      Copy,
      sky_triangle,
      [0, 1, 2],
      [],
      [sky(16), sky(8), sky(0), bits(1.0)],
      vertex_stride_hint=8,
    ),
  )
  for item in items {
    let uniforms : Array[Int32] = []
    push_matrix(uniforms, self.view.matrix)
    push_matrix(uniforms, item.model)
    push_matrix(uniforms, item.normal)
    push_matrix(uniforms, sun_matrix)
    for
      value in [
        item.red,
        item.green,
        item.blue,
        item.alpha,
        self.sun.x,
        self.sun.y,
        self.sun.z,
        if item.glow {
          1.0
        } else {
          0.0
        },
      ] {
      uniforms.push(bits(value))
    }
    commands.push(
      @gfx.new_draw_triangles_command(
        picture,
        solid_shader.force(),
        [@gfx.new_dst_region(0, 0, width, height, item.mesh.indices.length())],
        0,
        0,
        0,
        if item.alpha >= 1.0 {
          Copy
        } else {
          Alpha
        },
        item.mesh.vertex_data,
        item.mesh.indices,
        [shadow_id],
        uniforms,
        vertex_stride_hint=8,
      ),
    )
  }
  commands
}
