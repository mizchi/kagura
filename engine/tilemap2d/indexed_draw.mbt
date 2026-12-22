///|
pub fn append_tile_indexed_draw_commands(
  commands : Array[@gfx.DrawTrianglesCommand],
  table : TileAtlasTable,
  atlas_repository : @atlas.SimpleAtlasImageRepository,
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  dst_region : @gfx.DstRegion,
  tile_indices : Array[Int32],
  columns : Int32,
  origin_left : Double,
  origin_top : Double,
  tile_width : Double,
  tile_height : Double,
  uniform_dwords : Array[Int32],
) -> Int32 {
  let safe_columns = normalized_positive_int(columns)
  let rows = (tile_indices.length() + safe_columns - 1) / safe_columns
  append_tile_indexed_chunk_draw_commands(
    commands, table, atlas_repository, dst, shader, pipeline_id, uniform_hash, blend,
    dst_region, tile_indices, safe_columns, 0, 0, safe_columns, rows, origin_left,
    origin_top, tile_width, tile_height, uniform_dwords,
  )
}

///|
pub fn append_tile_indexed_chunk_draw_commands(
  commands : Array[@gfx.DrawTrianglesCommand],
  table : TileAtlasTable,
  atlas_repository : @atlas.SimpleAtlasImageRepository,
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  dst_region : @gfx.DstRegion,
  tile_indices : Array[Int32],
  columns : Int32,
  chunk_x : Int32,
  chunk_y : Int32,
  chunk_width : Int32,
  chunk_height : Int32,
  origin_left : Double,
  origin_top : Double,
  tile_width : Double,
  tile_height : Double,
  uniform_dwords : Array[Int32],
) -> Int32 {
  let quads = collect_chunk_tile_quads(
    table, atlas_repository, tile_indices, columns, chunk_x, chunk_y, chunk_width,
    chunk_height, origin_left, origin_top, tile_width, tile_height,
  )
  for quad in quads {
    let vertex_data : Array[Double] = []
    let indices : Array[Int32] = []
    append_quad_payload(vertex_data, indices, quad)
    commands.push(
      @gfx.new_draw_triangles_command(
        dst,
        shader,
        [dst_region],
        0,
        pipeline_id,
        uniform_hash,
        blend,
        vertex_data,
        indices,
        [quad.page_image_id],
        uniform_dwords,
        resource_cache_key=tilemap_draw_resource_cache_key(
          dst,
          shader,
          dst_region,
          blend,
          quad.page_image_id,
          vertex_data,
          indices,
          uniform_dwords,
        ),
      ),
    )
  }
  quads.length()
}

///|
pub fn append_tile_indexed_chunk_batched_draw_commands(
  commands : Array[@gfx.DrawTrianglesCommand],
  table : TileAtlasTable,
  atlas_repository : @atlas.SimpleAtlasImageRepository,
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  dst_region : @gfx.DstRegion,
  tile_indices : Array[Int32],
  columns : Int32,
  chunk_x : Int32,
  chunk_y : Int32,
  chunk_width : Int32,
  chunk_height : Int32,
  origin_left : Double,
  origin_top : Double,
  tile_width : Double,
  tile_height : Double,
  uniform_dwords : Array[Int32],
) -> Int32 {
  let quads = collect_chunk_tile_quads(
    table, atlas_repository, tile_indices, columns, chunk_x, chunk_y, chunk_width,
    chunk_height, origin_left, origin_top, tile_width, tile_height,
  )
  let page_ids : Array[Int32] = []
  let page_vertex_data : Array[Array[Double]] = []
  let page_indices : Array[Array[Int32]] = []
  for quad in quads {
    let mut slot = page_slot_of(page_ids, quad.page_image_id)
    if slot < 0 {
      page_ids.push(quad.page_image_id)
      page_vertex_data.push([])
      page_indices.push([])
      slot = page_ids.length() - 1
    }
    let vertex_data = page_vertex_data[slot]
    let indices = page_indices[slot]
    append_quad_payload(vertex_data, indices, quad)
    page_vertex_data[slot] = vertex_data
    page_indices[slot] = indices
  }
  for i in 0..<page_ids.length() {
    commands.push(
      @gfx.new_draw_triangles_command(
        dst,
        shader,
        [dst_region],
        0,
        pipeline_id,
        uniform_hash,
        blend,
        page_vertex_data[i],
        page_indices[i],
        [page_ids[i]],
        uniform_dwords,
        resource_cache_key=tilemap_draw_resource_cache_key(
          dst,
          shader,
          dst_region,
          blend,
          page_ids[i],
          page_vertex_data[i],
          page_indices[i],
          uniform_dwords,
        ),
      ),
    )
  }
  page_ids.length()
}

///|
pub fn append_tile_indexed_dirty_chunk_batched_draw_commands(
  commands : Array[@gfx.DrawTrianglesCommand],
  chunks : Array[TileChunkRect],
  table : TileAtlasTable,
  atlas_repository : @atlas.SimpleAtlasImageRepository,
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  dst_region : @gfx.DstRegion,
  tile_indices : Array[Int32],
  columns : Int32,
  origin_left : Double,
  origin_top : Double,
  tile_width : Double,
  tile_height : Double,
  uniform_dwords : Array[Int32],
) -> Int32 {
  let mut appended = 0
  for chunk in chunks {
    appended = appended +
      append_tile_indexed_chunk_batched_draw_commands(
        commands,
        table,
        atlas_repository,
        dst,
        shader,
        pipeline_id,
        uniform_hash,
        blend,
        dst_region,
        tile_indices,
        columns,
        chunk.tile_x,
        chunk.tile_y,
        chunk.tile_width,
        chunk.tile_height,
        origin_left,
        origin_top,
        tile_width,
        tile_height,
        uniform_dwords,
      )
  }
  appended
}

///|
pub fn TileChunkBatchCache::invalidate(self : TileChunkBatchCache) -> Unit {
  self.previous_visible_chunk = None
}

///|
pub fn TileChunkBatchCache::append_visible_dirty_chunk_batched_draw_commands(
  self : TileChunkBatchCache,
  commands : Array[@gfx.DrawTrianglesCommand],
  table : TileAtlasTable,
  atlas_repository : @atlas.SimpleAtlasImageRepository,
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  dst_region : @gfx.DstRegion,
  tile_indices : Array[Int32],
  columns : Int32,
  visible_chunk : TileChunkRect,
  origin_left : Double,
  origin_top : Double,
  tile_width : Double,
  tile_height : Double,
  uniform_dwords : Array[Int32],
) -> Int32 {
  let chunks : Array[TileChunkRect] = match self.previous_visible_chunk {
    Some(previous_visible_chunk) =>
      if tile_chunk_rect_eq(previous_visible_chunk, visible_chunk) {
        diff_visible_tile_index_chunks(
          self.previous_tile_indices,
          tile_indices,
          columns,
          self.chunk_size,
          visible_chunk,
        )
      } else {
        [visible_chunk]
      }
    None => [visible_chunk]
  }
  let appended = append_tile_indexed_dirty_chunk_batched_draw_commands(
    commands, chunks, table, atlas_repository, dst, shader, pipeline_id, uniform_hash,
    blend, dst_region, tile_indices, columns, origin_left, origin_top, tile_width,
    tile_height, uniform_dwords,
  )
  self.previous_tile_indices = copy_int_array(tile_indices)
  self.previous_visible_chunk = Some(visible_chunk)
  appended
}

///|
pub fn tile_indexed_chunk_draw_commands(
  table : TileAtlasTable,
  atlas_repository : @atlas.SimpleAtlasImageRepository,
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  dst_region : @gfx.DstRegion,
  tile_indices : Array[Int32],
  columns : Int32,
  chunk_x : Int32,
  chunk_y : Int32,
  chunk_width : Int32,
  chunk_height : Int32,
  origin_left : Double,
  origin_top : Double,
  tile_width : Double,
  tile_height : Double,
  uniform_dwords : Array[Int32],
) -> Array[@gfx.DrawTrianglesCommand] {
  let commands : Array[@gfx.DrawTrianglesCommand] = []
  let _ = append_tile_indexed_chunk_draw_commands(
    commands, table, atlas_repository, dst, shader, pipeline_id, uniform_hash, blend,
    dst_region, tile_indices, columns, chunk_x, chunk_y, chunk_width, chunk_height,
    origin_left, origin_top, tile_width, tile_height, uniform_dwords,
  )
  commands
}

///|
pub fn tile_indexed_chunk_batched_draw_commands(
  table : TileAtlasTable,
  atlas_repository : @atlas.SimpleAtlasImageRepository,
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  pipeline_id : Int32,
  uniform_hash : Int32,
  blend : @gfx.BlendMode,
  dst_region : @gfx.DstRegion,
  tile_indices : Array[Int32],
  columns : Int32,
  chunk_x : Int32,
  chunk_y : Int32,
  chunk_width : Int32,
  chunk_height : Int32,
  origin_left : Double,
  origin_top : Double,
  tile_width : Double,
  tile_height : Double,
  uniform_dwords : Array[Int32],
) -> Array[@gfx.DrawTrianglesCommand] {
  let commands : Array[@gfx.DrawTrianglesCommand] = []
  let _ = append_tile_indexed_chunk_batched_draw_commands(
    commands, table, atlas_repository, dst, shader, pipeline_id, uniform_hash, blend,
    dst_region, tile_indices, columns, chunk_x, chunk_y, chunk_width, chunk_height,
    origin_left, origin_top, tile_width, tile_height, uniform_dwords,
  )
  commands
}
