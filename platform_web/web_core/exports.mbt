///|
/// Stable ESM export facade. Implementations belong to the capability packages.

///|
#export_name("applyObjectPatch")
pub fn apply_object_patch(a0 : @core.Any, a1 : @core.Any) -> @core.Any {
  @ui_sync.apply_object_patch(a0, a1)
}

///|
#export_name("commandNeedsDepth")
pub fn command_needs_depth(a0 : @core.Any) -> Bool {
  @render.command_needs_depth(a0)
}

///|
#export_name("createControlInput")
pub fn create_control_input(a0 : @core.Any) -> @core.Any {
  @input.create_control_input(a0)
}

///|
#export_name("createDependencyGate")
pub fn create_dependency_gate() -> @core.Any {
  @ui_sync.create_dependency_gate()
}

///|
#export_name("createGamepadReader")
pub fn create_gamepad_reader(a0 : @core.Any) -> @core.Any {
  @input.create_gamepad_reader(a0)
}

///|
#export_name("createMotionPlayer")
pub fn create_motion_player(a0 : @core.Any) -> @core.Any {
  @playback.create_motion_player(a0)
}

///|
#export_name("equalDwords")
pub fn equal_dwords(a0 : @core.Any, a1 : @core.Any, a2 : @core.Any) -> Bool {
  @render.equal_dwords(a0, a1, a2)
}

///|
#export_name("getInstanceCount")
pub fn get_instance_count(a0 : @core.Any) -> Int32 {
  @render.get_instance_count(a0)
}

///|
#export_name("getResourceCacheKey")
pub fn get_resource_cache_key(a0 : @core.Any) -> Int32 {
  @render.get_resource_cache_key(a0)
}

///|
#export_name("installFrameProfiler")
pub fn install_frame_profiler(a0 : @core.Any) -> @core.Any {
  @diagnostics.install_frame_profiler(a0)
}

///|
#export_name("instanceUniformShader")
pub fn instance_uniform_shader(a0 : String, a1 : @core.Any) -> String {
  @render.instance_uniform_shader(a0, a1)
}

///|
#export_name("is3DShader")
pub fn is_3d_shader(a0 : String) -> Bool {
  @render.is_3d_shader(a0)
}

///|
#export_name("isStride32")
pub fn is_stride32(a0 : String) -> Bool {
  @render.is_stride32(a0)
}

///|
#export_name("isStride64")
pub fn is_stride64(a0 : String) -> Bool {
  @render.is_stride64(a0)
}

///|
#export_name("normalizeGamepad")
pub fn normalize_gamepad(a0 : @core.Any) -> @core.Any {
  @input.normalize_gamepad(a0)
}

///|
#export_name("parseTextureBindings")
pub fn parse_texture_bindings(a0 : String) -> @core.Any {
  @render.parse_texture_bindings(a0)
}

///|
#export_name("percentile")
pub fn percentile(a0 : @core.Any, a1 : Double) -> Double {
  @diagnostics.percentile(a0, a1)
}

///|
#export_name("readFrameProfile")
pub fn read_frame_profile(a0 : @core.Any) -> @core.Any {
  @diagnostics.read_frame_profile(a0)
}

///|
#export_name("registerGeometry")
pub fn register_geometry(
  a0 : @core.Any,
  a1 : @core.Any,
  a2 : @core.Any,
  a3 : @core.Any,
  a4 : @core.Any,
) -> @core.Any {
  @render.register_geometry(a0, a1, a2, a3, a4)
}

///|
#export_name("registerStaticGeometry")
pub fn register_static_geometry(
  a0 : @core.Any,
  a1 : @core.Any,
  a2 : @core.Any,
) -> @core.Any {
  @render.register_static_geometry(a0, a1, a2)
}

///|
#export_name("scaleClipEdge")
pub fn scale_clip_edge(a0 : Int32, a1 : Int32, a2 : Int32) -> Int32 {
  @regions.scale_edge(a0, a1, a2)
}

///|
#export_name("snapshotDrawGeometry")
pub fn snapshot_draw_geometry(
  a0 : @core.Any,
  a1 : @core.Any,
  a2 : @core.Any,
) -> @core.Any {
  @render.snapshot_draw_geometry(a0, a1, a2)
}

///|
#export_name("stickVector")
pub fn stick_vector(
  a0 : @core.Any,
  a1 : @core.Any,
  a2 : @core.Any,
  a3 : @core.Any,
) -> @core.Any {
  @input.stick_vector(a0, a1, a2, a3)
}

///|
#export_name("summarizeIntervals")
pub fn summarize_intervals(a0 : @core.Any) -> @core.Any {
  @diagnostics.summarize_intervals(a0)
}

///|
#export_name("unregisterGeometry")
pub fn unregister_geometry(a0 : @core.Any, a1 : @core.Any) -> Unit {
  @render.unregister_geometry(a0, a1)
}
