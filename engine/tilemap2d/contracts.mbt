///|
/// Tilemap-level draw-command builders.
///
/// Ebiten refs:
/// - internal/atlas/image.go
/// - internal/graphicscommand/command.go

///|
#derive(Debug)
pub struct AtlasTileDrawSpec {
  atlas_key : @atlas.AssetKey
  dst_region : @gfx.DstRegion
  left : Double
  top : Double
  right : Double
  bottom : Double
  uniform_dwords : Array[Int32]
}

///|
pub impl Show for AtlasTileDrawSpec with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
#derive(Debug)
pub struct TileAtlasEntry {
  tile_index : Int32
  atlas_key : @atlas.AssetKey
}

///|
pub impl Show for TileAtlasEntry with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
#derive(Debug)
pub struct TileAtlasTable {
  entries : Array[TileAtlasEntry]
}

///|
pub impl Show for TileAtlasTable with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
#derive(Debug)
pub struct TileChunkRect {
  tile_x : Int32
  tile_y : Int32
  tile_width : Int32
  tile_height : Int32
}

///|
pub impl Show for TileChunkRect with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
pub(all) struct TileChunkBatchCache {
  chunk_size : Int32
  mut previous_tile_indices : Array[Int32]
  mut previous_visible_chunk : TileChunkRect?
}

///|
#derive(Debug)
struct TileChunkOrigin {
  tile_x : Int32
  tile_y : Int32
}

///|
pub impl Show for TileChunkOrigin with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
pub fn new_atlas_tile_draw_spec(
  atlas_key : @atlas.AssetKey,
  dst_region : @gfx.DstRegion,
  left : Double,
  top : Double,
  right : Double,
  bottom : Double,
  uniform_dwords : Array[Int32],
) -> AtlasTileDrawSpec {
  { atlas_key, dst_region, left, top, right, bottom, uniform_dwords, }
}

///|
pub fn new_tile_atlas_entry(
  tile_index : Int32,
  atlas_key : @atlas.AssetKey,
) -> TileAtlasEntry {
  { tile_index, atlas_key, }
}

///|
pub fn new_tile_atlas_table(entries : Array[TileAtlasEntry]) -> TileAtlasTable {
  { entries, }
}

///|
pub fn new_tile_chunk_rect(
  tile_x : Int32,
  tile_y : Int32,
  tile_width : Int32,
  tile_height : Int32,
) -> TileChunkRect {
  { tile_x, tile_y, tile_width, tile_height, }
}

///|
pub fn TileChunkBatchCache::new(
  chunk_size : Int32,
  initial_tile_indices : Array[Int32],
) -> TileChunkBatchCache {
  {
    chunk_size: normalized_positive_int(chunk_size),
    previous_tile_indices: copy_int_array(initial_tile_indices),
    previous_visible_chunk: None,
  }
}

///|
pub extend AtlasTileDrawSpec with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AtlasTileDrawSpec with Show::{to_string, output}

///|
pub extend TileAtlasEntry with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend TileAtlasEntry with Show::{to_string, output}

///|
pub extend TileAtlasTable with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend TileAtlasTable with Show::{to_string, output}

///|
pub extend TileChunkRect with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend TileChunkRect with Show::{to_string, output}

///|
pub extend TileChunkOrigin with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend TileChunkOrigin with Show::{to_string, output}
