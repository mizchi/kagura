///|
pub fn resolve_tile_atlas_key(
  table : TileAtlasTable,
  tile_index : Int32,
) -> @atlas.AssetKey? {
  let mut out : @atlas.AssetKey? = None
  for entry in table.entries {
    if entry.tile_index == tile_index {
      out = Some(entry.atlas_key)
    }
  }
  out
}

///|
#derive(Debug)
struct ResolvedTileQuad {
  page_image_id : Int32
  left : Double
  top : Double
  right : Double
  bottom : Double
  u0 : Double
  v0 : Double
  u1 : Double
  v1 : Double
}

///|
pub impl Show for ResolvedTileQuad with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
fn normalized_positive_int(value : Int32) -> Int32 {
  if value <= 0 {
    1
  } else {
    value
  }
}

///|
fn resolve_tile_quad(
  table : TileAtlasTable,
  atlas_repository : @atlas.SimpleAtlasImageRepository,
  tile_index : Int32,
  left : Double,
  top : Double,
  right : Double,
  bottom : Double,
) -> ResolvedTileQuad? {
  if tile_index < 0 {
    None
  } else {
    match resolve_tile_atlas_key(table, tile_index) {
      Some(atlas_key) =>
        match @atlas.get_atlas_draw_source(atlas_repository, atlas_key) {
          Some(source) =>
            Some({
              page_image_id: source.page_image_id,
              left,
              top,
              right,
              bottom,
              u0: source.u0,
              v0: source.v0,
              u1: source.u1,
              v1: source.v1,
            })
          None => None
        }
      None => None
    }
  }
}

///|
fn collect_chunk_tile_quads(
  table : TileAtlasTable,
  atlas_repository : @atlas.SimpleAtlasImageRepository,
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
) -> Array[ResolvedTileQuad] {
  let safe_columns = normalized_positive_int(columns)
  let safe_chunk_width = if chunk_width <= 0 { 0 } else { chunk_width }
  let safe_chunk_height = if chunk_height <= 0 { 0 } else { chunk_height }
  let out : Array[ResolvedTileQuad] = []
  for y in 0..<safe_chunk_height {
    let row = chunk_y + y
    if row < 0 {
      continue
    }
    for x in 0..<safe_chunk_width {
      let column = chunk_x + x
      if column < 0 {
        continue
      }
      let index = row * safe_columns + column
      if index < 0 || index >= tile_indices.length() {
        continue
      }
      let left = origin_left + column.to_double() * tile_width
      let top = origin_top + row.to_double() * tile_height
      match
        resolve_tile_quad(
          table,
          atlas_repository,
          tile_indices[index],
          left,
          top,
          left + tile_width,
          top + tile_height,
        ) {
        Some(quad) => out.push(quad)
        None => ()
      }
    }
  }
  out
}

///|
fn append_quad_payload(
  vertex_data : Array[Double],
  indices : Array[Int32],
  quad : ResolvedTileQuad,
) -> Unit {
  let base = vertex_data.length() / 4
  vertex_data.push(quad.left)
  vertex_data.push(quad.top)
  vertex_data.push(quad.u0)
  vertex_data.push(quad.v0)
  vertex_data.push(quad.right)
  vertex_data.push(quad.top)
  vertex_data.push(quad.u1)
  vertex_data.push(quad.v0)
  vertex_data.push(quad.right)
  vertex_data.push(quad.bottom)
  vertex_data.push(quad.u1)
  vertex_data.push(quad.v1)
  vertex_data.push(quad.left)
  vertex_data.push(quad.bottom)
  vertex_data.push(quad.u0)
  vertex_data.push(quad.v1)
  indices.push(base)
  indices.push(base + 1)
  indices.push(base + 2)
  indices.push(base + 2)
  indices.push(base + 3)
  indices.push(base)
}

///|
fn page_slot_of(page_ids : Array[Int32], page_image_id : Int32) -> Int32 {
  let mut out = -1
  for i in 0..<page_ids.length() {
    if page_ids[i] == page_image_id {
      out = i
    }
  }
  out
}

// Mirrors mix_resource_cache_key in mizchi/gfx; local so the per-vertex
// hash chain runs inline without allocating a values array. See
// renderer2d/atlas_quad.mbt for rationale.

///|
fn mix_cache_key(seed : Int32, value : Int32) -> Int32 {
  seed * 16777619 + value + 31
}

// Cheap deterministic 32-bit hash for a Double in non-functional cache_key
// metadata. Avoids the int64 round-trip in @gfx.double_to_f32_bits.

///|
fn double_cache_bits(v : Double) -> Int32 {
  (v * 4096.0).to_int()
}

///|
fn tilemap_draw_resource_cache_key(
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  dst_region : @gfx.DstRegion,
  blend : @gfx.BlendMode,
  page_image_id : Int32,
  vertex_data : Array[Double],
  indices : Array[Int32],
  uniform_dwords : Array[Int32],
) -> Int32 {
  let mut hash = 0x54494C45
  hash = mix_cache_key(hash, dst.id)
  hash = mix_cache_key(hash, dst.width)
  hash = mix_cache_key(hash, dst.height)
  hash = mix_cache_key(hash, shader.id)
  hash = mix_cache_key(hash, dst_region.x)
  hash = mix_cache_key(hash, dst_region.y)
  hash = mix_cache_key(hash, dst_region.width)
  hash = mix_cache_key(hash, dst_region.height)
  hash = mix_cache_key(hash, dst_region.index_count)
  hash = mix_cache_key(hash, @gfx.BlendMode::to_int(blend))
  hash = mix_cache_key(hash, page_image_id)
  hash = mix_cache_key(hash, vertex_data.length())
  hash = mix_cache_key(hash, indices.length())
  hash = mix_cache_key(hash, uniform_dwords.length())
  for value in vertex_data {
    hash = mix_cache_key(hash, double_cache_bits(value))
  }
  for index in indices {
    hash = mix_cache_key(hash, index)
  }
  for dword in uniform_dwords {
    hash = mix_cache_key(hash, dword)
  }
  if hash == 0 {
    1
  } else {
    hash
  }
}

///|
pub extend ResolvedTileQuad with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend ResolvedTileQuad with Show::{to_string, output}
