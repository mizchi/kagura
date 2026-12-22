///|
fn safe_chunk_end(start : Int32, length : Int32) -> Int32 {
  if length <= 0 {
    start
  } else {
    start + length
  }
}

///|
fn intersect_tile_chunk_rect(
  lhs : TileChunkRect,
  rhs : TileChunkRect,
) -> TileChunkRect? {
  let left = if lhs.tile_x > rhs.tile_x { lhs.tile_x } else { rhs.tile_x }
  let top = if lhs.tile_y > rhs.tile_y { lhs.tile_y } else { rhs.tile_y }
  let lhs_right = safe_chunk_end(lhs.tile_x, lhs.tile_width)
  let rhs_right = safe_chunk_end(rhs.tile_x, rhs.tile_width)
  let lhs_bottom = safe_chunk_end(lhs.tile_y, lhs.tile_height)
  let rhs_bottom = safe_chunk_end(rhs.tile_y, rhs.tile_height)
  let right = if lhs_right < rhs_right { lhs_right } else { rhs_right }
  let bottom = if lhs_bottom < rhs_bottom { lhs_bottom } else { rhs_bottom }
  if right <= left || bottom <= top {
    None
  } else {
    Some({
      tile_x: left,
      tile_y: top,
      tile_width: right - left,
      tile_height: bottom - top,
    })
  }
}

///|
pub fn clip_tile_chunks_to_visible(
  chunks : Array[TileChunkRect],
  visible_chunk : TileChunkRect,
) -> Array[TileChunkRect] {
  let out : Array[TileChunkRect] = []
  for chunk in chunks {
    match intersect_tile_chunk_rect(chunk, visible_chunk) {
      Some(value) => out.push(value)
      None => ()
    }
  }
  out
}

///|
fn floor_to_int(value : Double) -> Int32 {
  let truncated = value.to_int()
  if value < truncated.to_double() {
    truncated - 1
  } else {
    truncated
  }
}

///|
pub fn estimate_visible_tile_chunk(
  map_columns : Int32,
  map_rows : Int32,
  origin_left : Double,
  origin_top : Double,
  tile_width : Double,
  tile_height : Double,
  view_left : Double,
  view_top : Double,
  view_right : Double,
  view_bottom : Double,
  margin_tiles : Int32,
) -> TileChunkRect {
  let safe_columns = if map_columns <= 0 { 0 } else { map_columns }
  let safe_rows = if map_rows <= 0 { 0 } else { map_rows }
  if safe_columns == 0 ||
    safe_rows == 0 ||
    tile_width <= 0.0 ||
    tile_height <= 0.0 {
    { tile_x: 0, tile_y: 0, tile_width: 0, tile_height: 0, }
  } else {
    let margin = if margin_tiles < 0 { 0 } else { margin_tiles }
    let start_x = floor_to_int((view_left - origin_left) / tile_width) - margin
    let start_y = floor_to_int((view_top - origin_top) / tile_height) - margin
    let end_x = floor_to_int((view_right - origin_left) / tile_width) +
      1 +
      margin
    let end_y = floor_to_int((view_bottom - origin_top) / tile_height) +
      1 +
      margin
    let clamped_x0 = if start_x < 0 {
      0
    } else if start_x > safe_columns {
      safe_columns
    } else {
      start_x
    }
    let clamped_y0 = if start_y < 0 {
      0
    } else if start_y > safe_rows {
      safe_rows
    } else {
      start_y
    }
    let clamped_x1 = if end_x < 0 {
      0
    } else if end_x > safe_columns {
      safe_columns
    } else {
      end_x
    }
    let clamped_y1 = if end_y < 0 {
      0
    } else if end_y > safe_rows {
      safe_rows
    } else {
      end_y
    }
    let width = if clamped_x1 <= clamped_x0 {
      0
    } else {
      clamped_x1 - clamped_x0
    }
    let height = if clamped_y1 <= clamped_y0 {
      0
    } else {
      clamped_y1 - clamped_y0
    }
    {
      tile_x: clamped_x0,
      tile_y: clamped_y0,
      tile_width: width,
      tile_height: height,
    }
  }
}

///|
fn copy_int_array(values : Array[Int32]) -> Array[Int32] {
  let out : Array[Int32] = []
  for value in values {
    out.push(value)
  }
  out
}

///|
fn tile_chunk_rect_eq(lhs : TileChunkRect, rhs : TileChunkRect) -> Bool {
  lhs.tile_x == rhs.tile_x &&
  lhs.tile_y == rhs.tile_y &&
  lhs.tile_width == rhs.tile_width &&
  lhs.tile_height == rhs.tile_height
}
