///|
pub fn append_atlas_tilemap_draw_commands(
  commands : Array[@gfx.DrawTrianglesCommand],
  atlas_repository : @atlas.SimpleAtlasImageRepository,
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  specs : Array[AtlasTileDrawSpec],
) -> Int32 {
  let mut appended = 0
  for spec in specs {
    let ok = @sprite2d.append_atlas_sprite_draw_command(
      commands,
      atlas_repository,
      spec.atlas_key,
      dst,
      shader,
      spec.dst_region,
      0,
      pipeline_id,
      uniform_hash,
      blend,
      spec.left,
      spec.top,
      spec.right,
      spec.bottom,
      spec.uniform_dwords,
    )
    if ok {
      appended = appended + 1
    }
  }
  appended
}

///|
pub fn atlas_tilemap_draw_commands(
  atlas_repository : @atlas.SimpleAtlasImageRepository,
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  specs : Array[AtlasTileDrawSpec],
) -> Array[@gfx.DrawTrianglesCommand] {
  let commands : Array[@gfx.DrawTrianglesCommand] = []
  let _ = append_atlas_tilemap_draw_commands(
    commands, atlas_repository, dst, shader, pipeline_id, uniform_hash, blend, specs,
  )
  commands
}
