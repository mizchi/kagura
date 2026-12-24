///|
/// What a shader reads at one binding of group 0.
priv enum Resource {
  SampledTexture
  TextureSampler
}

///|
/// A WGSL shader of a draw command: vertices of 4, 8 or 16 floats, uniforms at
/// binding 0, then textures and samplers. The browser renderer
/// (`platform_web/host/kagura-gfx.js`) follows the same contract.
priv struct Program {
  id : Int32
  source : String
  /// False for the built-in 2D shader, whose source is not WGSL.
  is_wgsl : Bool
  /// Floats per vertex when the command does not say.
  stride : Int32
  /// Sorted by binding.
  resources : Array[(Int32, Resource)]
  /// `None` for a shader that does not compile.
  pipelines : Map[Int64, ProgramPipeline?]
}

///|
priv struct ProgramPipeline {
  pipeline : @wgpu.RenderPipeline
  layout : @wgpu.BindGroupLayout
}

///|
fn Program::new(handle : @gfx.ShaderHandle) -> Program {
  let code = handle.source
    .iter()
    .filter(c => !c.is_ascii_whitespace())
    .collect()
    |> String::from_array
  let stride = if !code.contains("position:vec3<f32>") {
    4
  } else if code.contains("joints:vec4<f32>") &&
    code.contains("weights:vec4<f32>") {
    16
  } else {
    8
  }
  {
    id: handle.id,
    source: handle.source,
    is_wgsl: code.contains("@vertex"),
    stride,
    resources: find_resources(code),
    pipelines: Map([]),
  }
}

///|
/// `code` has no whitespace: `@binding(1)vartex:texture_2d<f32>;`. A uniform is
/// declared `var<uniform>name` and is not in the result.
fn find_resources(code : String) -> Array[(Int32, Resource)] {
  let resources = []
  for part in code.split("@binding(") {
    guard part.find(")var") is Some(end) &&
      part.find(":") is Some(colon) &&
      colon > end &&
      !part[end:colon].contains("<") else {
      continue
    }
    let binding = @string.parse_int(part[:end]) catch { _ => continue }
    let kind = part[colon + 1:]
    if kind.has_prefix("texture_2d") {
      resources.push((binding, SampledTexture))
    } else if kind.has_prefix("sampler") {
      resources.push((binding, TextureSampler))
    }
  }
  resources.sort_by_key(resource => resource.0)
  resources
}

///|
fn Program::release(self : Program) -> Unit {
  for _, pipeline in self.pipelines {
    if pipeline is Some(pipeline) {
      pipeline.layout.release()
      pipeline.pipeline.release()
    }
  }
}

///|
/// Programs by shader id. Different sources under one id are kept apart.
priv struct Programs {
  by_id : Map[Int32, Array[Program]]
  /// Consecutive commands mostly share their shader.
  mut last : Program?
}

///|
fn Programs::new() -> Programs {
  { by_id: Map([]), last: None, }
}

///|
fn Programs::find(self : Programs, handle : @gfx.ShaderHandle) -> Program {
  if self.last is Some(program) &&
    program.id == handle.id &&
    physical_equal(program.source, handle.source) {
    return program
  }
  let programs = self.by_id.get_or_init(handle.id, () => [])
  let program = match
    programs
    .iter()
    .find_first(program => {
      physical_equal(program.source, handle.source) ||
      program.source == handle.source
    }) {
    Some(program) => program
    None => {
      let program = Program::new(handle)
      programs.push(program)
      program
    }
  }
  self.last = Some(program)
  program
}

///|
extern "C" fn bind_group_new(
  layout : @wgpu_c.BindGroupLayout,
  capacity : Int32,
) -> @wgpu_c.WGPUBindGroupDescriptorPtr = "kagura_bind_group_new"

///|
extern "C" fn bind_group_add_buffer(
  descriptor : @wgpu_c.WGPUBindGroupDescriptorPtr,
  binding : Int32,
  buffer : @wgpu_c.Buffer,
  offset : UInt64,
  size : UInt64,
) = "kagura_bind_group_add_buffer"

///|
extern "C" fn bind_group_add_sampler(
  descriptor : @wgpu_c.WGPUBindGroupDescriptorPtr,
  binding : Int32,
  sampler : @wgpu_c.Sampler,
) = "kagura_bind_group_add_sampler"

///|
extern "C" fn bind_group_add_texture(
  descriptor : @wgpu_c.WGPUBindGroupDescriptorPtr,
  binding : Int32,
  view : @wgpu_c.TextureView,
) = "kagura_bind_group_add_texture"

///|
extern "C" fn bind_group_free(descriptor : @wgpu_c.WGPUBindGroupDescriptorPtr) = "kagura_bind_group_free"

///|
/// 3D draws test and write depth, and leave out triangles that face away.
fn uses_depth(stride : Int32) -> Bool {
  stride >= 8
}

///|
fn create_program_pipeline(
  device : @wgpu.Device,
  source : String,
  format : @wgpu.TextureFormat,
  blend : @gfx.BlendEquation,
  stride : Int32,
  msaa~ : Bool,
  raster~ : @services.RasterState?,
) -> @wgpu.RenderPipeline raise {
  let shader = device.create_shader_module_wgsl(source)
  defer shader.release()
  let builder = @wgpu.RenderPipelineDescBuilder::new(shader)
  defer builder.free()
  builder.set_entry_points("vs_main", "fs_main")
  builder.set_color_target_format(format)
  builder.set_vertex_buffer_layout(
    (stride * 4).to_uint64(),
    @wgpu.VERTEX_STEP_MODE_VERTEX,
  )
  if stride == 4 {
    builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X2, 0UL, 0U)
    builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X2, 8UL, 1U)
  } else {
    // Position, normal, UV; then joints and weights.
    builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X3, 0UL, 0U)
    builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X3, 12UL, 1U)
    builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X2, 24UL, 2U)
  }
  if stride == 16 {
    builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X4, 32UL, 3U)
    builder.add_vertex_attribute(@wgpu.VERTEX_FORMAT_FLOAT32X4, 48UL, 4U)
  }
  set_blend(builder, blend)
  if msaa {
    builder.set_multisample(MSAA_SAMPLES)
  }
  let cull = match raster {
    Some({ cull: Some(cull), .. }) => cull
    _ => if uses_depth(stride) { CullBack } else { CullNone }
  }
  builder.set_cull_mode_u32(
    match cull {
      CullNone => @wgpu.CULL_MODE_NONE
      CullFront => @wgpu.CULL_MODE_FRONT
      CullBack => @wgpu.CULL_MODE_BACK
    },
  )
  if uses_depth(stride) {
    let compare = match raster {
      Some({ depth_compare: Some(compare), .. }) => compare
      _ => Less
    }
    let write = match raster {
      Some({ depth_write: Some(write), .. }) => write
      _ => true
    }
    builder.set_depth_stencil(
      @wgpu.TextureFormat::from_u32(@wgpu.TEXTURE_FORMAT_DEPTH24_PLUS),
      depth_write_enabled=write,
      depth_compare_u32=match compare {
        Less => @wgpu.COMPARE_FUNCTION_LESS
        LessEqual => @wgpu.COMPARE_FUNCTION_LESS_EQUAL
        Always => @wgpu.COMPARE_FUNCTION_ALWAYS
      },
    )
  }
  builder.create_pipeline(device)
}

///|
/// A number below 64 for each state.
fn raster_key(state : @services.RasterState?) -> Int32 {
  guard state is Some({ cull, depth_compare, depth_write, }) else { return 0 }
  let cull = match cull {
    None => 0
    Some(CullNone) => 1
    Some(CullFront) => 2
    Some(CullBack) => 3
  }
  let compare = match depth_compare {
    None => 0
    Some(Less) => 1
    Some(LessEqual) => 2
    Some(Always) => 3
  }
  let write = match depth_write {
    None => 0
    Some(false) => 1
    Some(true) => 2
  }
  cull | (compare << 2) | (write << 4)
}

///|
/// `None` when the GPU rejects the shader. That is reported once.
fn Renderer::program_pipeline(
  self : Renderer,
  draw : ShadedDraw,
  blend : @gfx.BlendEquation,
  output : Output,
) -> ProgramPipeline? raise {
  let program = draw.program
  let raster = @services.shader_raster_state(program.id)
  let key = pipeline_key(blend, output) |
    ((draw.stride / 8).to_int64() << 27) |
    (raster_key(raster).to_int64() << 29)
  if program.pipelines.get(key) is Some(pipeline) {
    return pipeline
  }
  self.device.push_error_scope(@wgpu.ERROR_FILTER_VALIDATION)
  errdefer self.device.pop_error_scope_sync(self.instance) |> ignore
  let pipeline = create_program_pipeline(
    self.device,
    program.source,
    self.output_format(output),
    blend,
    draw.stride,
    msaa=output.msaa,
    raster~,
  )
  let result = self.device.pop_error_scope_sync_result(self.instance)
  let created = if result.error_type == @wgpu.ERROR_TYPE_NO_ERROR {
    Some({ pipeline, layout: pipeline.get_bind_group_layout(0U), })
  } else {
    println(
      "native_runtime_hooks: shader \{program.id} cannot be used: \{result.message}",
    )
    pipeline.release()
    None
  }
  program.pipelines[key] = created
  created
}

///|
/// A sampler reads the texture declared before it: images are drawn with hard
/// pixels, render targets smoothly.
fn Renderer::program_bind_group(
  self : Renderer,
  draw : ShadedDraw,
  layout : @wgpu.BindGroupLayout,
) -> @wgpu.BindGroup raise {
  let resources = draw.program.resources
  let descriptor = bind_group_new(layout.raw_handle(), resources.length() + 1)
  defer bind_group_free(descriptor)
  bind_group_add_buffer(
    descriptor,
    0,
    self.uniforms.buffer.raw_handle(),
    draw.uniform_offset.to_uint64(),
    draw.uniform_size.to_uint64(),
  )
  let mut next_image = 0
  let mut sampler = self.linear
  for entry in resources {
    let (binding, resource) = entry
    match resource {
      SampledTexture => {
        let id = draw.images.get(next_image).unwrap_or(0)
        next_image += 1
        let (view, own_sampler) = self.sampled(id)
        sampler = own_sampler
        bind_group_add_texture(descriptor, binding, view.raw_handle())
      }
      TextureSampler =>
        bind_group_add_sampler(descriptor, binding, sampler.raw_handle())
    }
  }
  self.device.create_bind_group_ptr(descriptor)
}
