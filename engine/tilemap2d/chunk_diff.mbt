///|
fn tile_chunk_origin_eq(lhs : TileChunkOrigin, rhs : TileChunkOrigin) -> Bool {
  lhs.tile_x == rhs.tile_x && lhs.tile_y == rhs.tile_y
}

///|
fn contains_tile_chunk_origin(
  origins : Array[TileChunkOrigin],
  origin : TileChunkOrigin,
) -> Bool {
  let mut found = false
  for current in origins {
    if tile_chunk_origin_eq(current, origin) {
      found = true
    }
  }
  found
}

///|
pub fn diff_tile_index_chunks(
  previous_tile_indices : Array[Int32],
  next_tile_indices : Array[Int32],
  columns : Int32,
  chunk_size : Int32,
) -> Array[TileChunkRect] {
  let safe_columns = normalized_positive_int(columns)
  let safe_chunk_size = normalized_positive_int(chunk_size)
  let max_len = if previous_tile_indices.length() > next_tile_indices.length() {
    previous_tile_indices.length()
  } else {
    next_tile_indices.length()
  }
  let rows = if max_len == 0 {
    0
  } else {
    (max_len + safe_columns - 1) / safe_columns
  }
  let origins : Array[TileChunkOrigin] = []
  for i in 0..<max_len {
    let previous_value = if i < previous_tile_indices.length() {
      previous_tile_indices[i]
    } else {
      -1
    }
    let next_value = if i < next_tile_indices.length() {
      next_tile_indices[i]
    } else {
      -1
    }
    if previous_value == next_value {
      continue
    }
    let column = i % safe_columns
    let row = i / safe_columns
    let origin = {
      tile_x: column / safe_chunk_size * safe_chunk_size,
      tile_y: row / safe_chunk_size * safe_chunk_size,
    }
    if !contains_tile_chunk_origin(origins, origin) {
      origins.push(origin)
    }
  }
  let out : Array[TileChunkRect] = []
  for origin in origins {
    let width = if origin.tile_x >= safe_columns {
      0
    } else if origin.tile_x + safe_chunk_size > safe_columns {
      safe_columns - origin.tile_x
    } else {
      safe_chunk_size
    }
    let height = if origin.tile_y >= rows {
      0
    } else if origin.tile_y + safe_chunk_size > rows {
      rows - origin.tile_y
    } else {
      safe_chunk_size
    }
    if width > 0 && height > 0 {
      out.push({
        tile_x: origin.tile_x,
        tile_y: origin.tile_y,
        tile_width: width,
        tile_height: height,
      })
    }
  }
  out
}

///|
pub fn diff_visible_tile_index_chunks(
  previous_tile_indices : Array[Int32],
  next_tile_indices : Array[Int32],
  columns : Int32,
  chunk_size : Int32,
  visible_chunk : TileChunkRect,
) -> Array[TileChunkRect] {
  let chunks = diff_tile_index_chunks(
    previous_tile_indices, next_tile_indices, columns, chunk_size,
  )
  clip_tile_chunks_to_visible(chunks, visible_chunk)
}
