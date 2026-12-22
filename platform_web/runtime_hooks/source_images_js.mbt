///|
priv struct SyncedSourceGeneration {
  image_id : Int32
  generation : Int32
}

///|
priv struct SourceImageCacheEntry {
  image_id : Int32
  width : Int32
  height : Int32
  pixels_rgba8 : Array[Int32]
}

///|
let synced_source_generations : Ref[Array[SyncedSourceGeneration]] = Ref([])

///|
let source_image_cache : Ref[Array[SourceImageCacheEntry]] = Ref([])

///|
let gpu_texture_dirty : Ref[Array[Int32]] = Ref([])

///|
fn mark_gpu_texture_dirty(image_id : Int32) -> Unit {
  for id in gpu_texture_dirty.val {
    if id == image_id {
      return
    }
  }
  gpu_texture_dirty.val.push(image_id)
}

///|
fn clear_gpu_texture_dirty() -> Unit {
  gpu_texture_dirty.val = []
}

///|
fn normalized_size(value : Int32) -> Int32 {
  if value <= 0 {
    1
  } else {
    value
  }
}

///|
fn normalized_source_generation(generation : Int32) -> Int32 {
  if generation <= 0 {
    1
  } else {
    generation
  }
}

///|
fn synced_source_generation_at(image_id : Int32) -> Int32 {
  let mut generation = 0
  for entry in synced_source_generations.val {
    if entry.image_id == image_id {
      generation = entry.generation
    }
  }
  generation
}

///|
fn set_synced_source_generation(image_id : Int32, generation : Int32) -> Unit {
  let next : Array[SyncedSourceGeneration] = []
  let mut replaced = false
  let safe_generation = normalized_source_generation(generation)
  for entry in synced_source_generations.val {
    if entry.image_id == image_id {
      next.push({ image_id, generation: safe_generation, })
      replaced = true
    } else {
      next.push(entry)
    }
  }
  if !replaced {
    next.push({ image_id, generation: safe_generation, })
  }
  synced_source_generations.val = next
}

///|
fn clear_synced_source_generations() -> Unit {
  synced_source_generations.val = []
}

///|
fn drop_synced_source_generation(image_id : Int32) -> Unit {
  let next : Array[SyncedSourceGeneration] = []
  for entry in synced_source_generations.val {
    if entry.image_id != image_id {
      next.push(entry)
    }
  }
  synced_source_generations.val = next
}

///|
fn expected_rgba8_channel_count(width : Int32, height : Int32) -> Int32 {
  normalized_size(width) * normalized_size(height) * 4
}

///|
fn has_valid_rgba8_payload(
  rgba8_channels : Array[Int32],
  width : Int32,
  height : Int32,
) -> Bool {
  let expected = expected_rgba8_channel_count(width, height)
  expected > 0 && rgba8_channels.length() >= expected
}

///|
fn clamp_u8_channel(value : Int32) -> Int32 {
  if value < 0 {
    0
  } else if value > 255 {
    255
  } else {
    value
  }
}

///|
fn normalized_rgba8_channels(
  rgba8_channels : Array[Int32],
  width : Int32,
  height : Int32,
) -> Array[Int32] {
  let expected = expected_rgba8_channel_count(width, height)
  let out : Array[Int32] = []
  if expected <= 0 || rgba8_channels.length() < expected {
    out
  } else {
    for i in 0..<expected {
      out.push(clamp_u8_channel(rgba8_channels[i]))
    }
    out
  }
}

///|
fn source_image_cache_entry_at(image_id : Int32) -> SourceImageCacheEntry? {
  let mut out : SourceImageCacheEntry? = None
  for entry in source_image_cache.val {
    if entry.image_id == image_id {
      out = Some(entry)
    }
  }
  out
}

///|
fn set_source_image_cache_entry(next_entry : SourceImageCacheEntry) -> Unit {
  let next : Array[SourceImageCacheEntry] = []
  let mut replaced = false
  for entry in source_image_cache.val {
    if entry.image_id == next_entry.image_id {
      next.push(next_entry)
      replaced = true
    } else {
      next.push(entry)
    }
  }
  if !replaced {
    next.push(next_entry)
  }
  source_image_cache.val = next
  publish_source_image_for_headless(next_entry)
}

///|
/// Mirror a source image out to the headless frame renderer.
///
/// The CPU rasterizer that renders a frame without a GPU lives in
/// `kagura_engine`, and it cannot reach these pixels directly: `platform/` sits
/// below `engine/` in the dependency order, and `kagura_platform` has no
/// texture seam because the real upload path runs from here straight to
/// `__kaguraGfx`. So the pixels cross on a global, the same way `engine/ui`'s
/// snapshot reaches the Node tooling.
///
/// Every register and patch lands here, so this is the one place that sees the
/// final pixel state of an image whatever route produced it.
fn publish_source_image_for_headless(entry : SourceImageCacheEntry) -> Unit {
  if !js_headless_render_requested() {
    return
  }
  let pixels : Array[Byte] = []
  for channel in entry.pixels_rgba8 {
    pixels.push(
      if channel < 0 {
        b'\x00'
      } else if channel > 255 {
        b'\xFF'
      } else {
        channel.to_byte()
      },
    )
  }
  js_publish_source_image(
    entry.image_id,
    entry.width,
    entry.height,
    Bytes::from_array(pixels),
  )
}

///|
/// True only while a headless frame render is in flight. A shipping page must
/// not pay to mirror every atlas page into a JS object on every upload.
extern "js" fn js_headless_render_requested() -> Bool =
  #| () => globalThis.__kaguraHeadless != null

///|
extern "js" fn js_publish_source_image(
  image_id : Int32,
  width : Int32,
  height : Int32,
  pixels : Bytes,
) -> Unit =
  #| (image_id, width, height, pixels) => {
  #|   const images = (globalThis.__kaguraSourceImages ??= []);
  #|   const entry = { image_id, width, height, pixels };
  #|   const at = images.findIndex((image) => image.image_id === image_id);
  #|   if (at < 0) images.push(entry); else images[at] = entry;
  #| }

///|
fn clear_source_image_cache() -> Unit {
  source_image_cache.val = []
}

///|
pub fn register_source_image_palette(
  source_image_id : Int32,
  _palette : @atlas.ImagePalette2x2,
) -> Unit {
  if source_image_id < 0 {
    return
  }
  let mut width = 1
  let mut height = 1
  let mut pixels_rgba8 : Array[Int32] = []
  match source_image_cache_entry_at(source_image_id) {
    Some(entry) => {
      width = entry.width
      height = entry.height
      pixels_rgba8 = entry.pixels_rgba8
    }
    None => ()
  }
  set_source_image_cache_entry({
    image_id: source_image_id,
    width,
    height,
    pixels_rgba8,
  })
  drop_synced_source_generation(source_image_id)
}

///|
pub fn register_source_image_solid_color(
  source_image_id : Int32,
  color : @atlas.Rgba,
) -> Unit {
  register_source_image_palette(
    source_image_id,
    @atlas.new_solid_palette(color),
  )
}

///|
pub fn register_source_image_rgba8(
  source_image_id : Int32,
  width : Int32,
  height : Int32,
  rgba8_channels : Array[Int32],
) -> Unit {
  if source_image_id < 0 {
    return
  }
  let safe_width = normalized_size(width)
  let safe_height = normalized_size(height)
  let pixels_rgba8 = normalized_rgba8_channels(
    rgba8_channels, safe_width, safe_height,
  )
  if pixels_rgba8.length() == 0 {
    return
  }
  set_source_image_cache_entry({
    image_id: source_image_id,
    width: safe_width,
    height: safe_height,
    pixels_rgba8,
  })
  drop_synced_source_generation(source_image_id)
  mark_gpu_texture_dirty(source_image_id)
}

///|
pub fn patch_source_image_rgba8(
  source_image_id : Int32,
  width : Int32,
  height : Int32,
  dirty_x : Int32,
  dirty_y : Int32,
  dirty_width : Int32,
  dirty_height : Int32,
  rgba8_channels : Array[Int32],
) -> Bool {
  if source_image_id < 0 {
    return false
  }
  let safe_width = normalized_size(width)
  let safe_height = normalized_size(height)
  if !has_valid_rgba8_payload(rgba8_channels, safe_width, safe_height) {
    return false
  }
  match source_image_cache_entry_at(source_image_id) {
    Some(entry) =>
      if entry.width != safe_width ||
        entry.height != safe_height ||
        !has_valid_rgba8_payload(entry.pixels_rgba8, safe_width, safe_height) {
        false
      } else {
        let x0 = if dirty_x < 0 {
          0
        } else if dirty_x > safe_width {
          safe_width
        } else {
          dirty_x
        }
        let y0 = if dirty_y < 0 {
          0
        } else if dirty_y > safe_height {
          safe_height
        } else {
          dirty_y
        }
        let x1_raw = dirty_x + dirty_width
        let y1_raw = dirty_y + dirty_height
        let x1 = if x1_raw < 0 {
          0
        } else if x1_raw > safe_width {
          safe_width
        } else {
          x1_raw
        }
        let y1 = if y1_raw < 0 {
          0
        } else if y1_raw > safe_height {
          safe_height
        } else {
          y1_raw
        }
        if x1 <= x0 || y1 <= y0 {
          false
        } else {
          let next_pixels = entry.pixels_rgba8
          for y in y0..<y1 {
            for x in x0..<x1 {
              let base = (y * safe_width + x) * 4
              next_pixels[base] = clamp_u8_channel(rgba8_channels[base])
              next_pixels[base + 1] = clamp_u8_channel(rgba8_channels[base + 1])
              next_pixels[base + 2] = clamp_u8_channel(rgba8_channels[base + 2])
              next_pixels[base + 3] = clamp_u8_channel(rgba8_channels[base + 3])
            }
          }
          set_source_image_cache_entry({
            image_id: source_image_id,
            width: safe_width,
            height: safe_height,
            pixels_rgba8: next_pixels,
          })
          drop_synced_source_generation(source_image_id)
          mark_gpu_texture_dirty(source_image_id)
          true
        }
      }
    None => false
  }
}

///|
pub fn clear_source_image_palettes() -> Unit {
  clear_source_image_cache()
  clear_synced_source_generations()
}

///|
pub fn sync_source_image_palettes(
  bindings : Array[@atlas.ImagePaletteBinding],
) -> Int32 {
  let mut count = 0
  for binding in bindings {
    if binding.image_id >= 0 {
      register_source_image_palette(binding.image_id, binding.palette)
      count = count + 1
    }
  }
  count
}

///|
pub fn sync_source_image_palettes_from_repository(
  repository : @atlas.SimpleImageRepository,
) -> Int32 {
  sync_source_image_palettes(@atlas.list_image_palette_bindings(repository))
}

///|
pub fn sync_source_images(bindings : Array[@atlas.SourceImageBinding]) -> Int32 {
  let mut count = 0
  for binding in bindings {
    if binding.image_id < 0 {
      continue
    }
    let generation = normalized_source_generation(binding.generation)
    if synced_source_generation_at(binding.image_id) == generation {
      continue
    }
    let required_channels = expected_rgba8_channel_count(
      binding.width,
      binding.height,
    )
    if required_channels > 0 &&
      binding.pixels_rgba8.length() >= required_channels {
      let mut patched = false
      match binding.dirty_rect {
        Some(rect) => {
          let full_rect = rect.x <= 0 &&
            rect.y <= 0 &&
            rect.width >= normalized_size(binding.width) &&
            rect.height >= normalized_size(binding.height)
          if !full_rect {
            patched = patch_source_image_rgba8(
              binding.image_id,
              binding.width,
              binding.height,
              rect.x,
              rect.y,
              rect.width,
              rect.height,
              binding.pixels_rgba8,
            )
          }
        }
        None => ()
      }
      if !patched {
        register_source_image_rgba8(
          binding.image_id,
          binding.width,
          binding.height,
          binding.pixels_rgba8,
        )
      }
    } else {
      register_source_image_palette(binding.image_id, binding.palette)
    }
    set_synced_source_generation(binding.image_id, generation)
    count = count + 1
  }
  count
}

///|
pub fn sync_source_images_from_repository(
  repository : @atlas.SimpleImageRepository,
) -> Int32 {
  sync_source_images(@atlas.list_source_image_bindings(repository))
}

///|
pub fn sync_dirty_source_images_from_repository(
  repository : @atlas.SimpleImageRepository,
) -> Int32 {
  let count = sync_source_images(
    @atlas.list_dirty_source_image_bindings(repository),
  )
  let _ = @atlas.clear_source_image_dirty_flags(repository)
  count
}

///|
pub fn sync_dirty_atlas_pages_from_repository(
  repository : @atlas.SimpleAtlasImageRepository,
) -> Int32 {
  let count = sync_source_images(
    @atlas.list_dirty_atlas_page_bindings(repository),
  )
  let _ = @atlas.clear_dirty_atlas_page_flags(repository)
  count
}

///|
pub fn source_image_cache_count() -> Int32 {
  source_image_cache.val.length()
}

///|
pub fn source_image_generation(image_id : Int32) -> Int32 {
  synced_source_generation_at(image_id)
}

///|
pub fn source_image_width(image_id : Int32) -> Int32 {
  match source_image_cache_entry_at(image_id) {
    Some(entry) => entry.width
    None => 0
  }
}

///|
pub fn source_image_height(image_id : Int32) -> Int32 {
  match source_image_cache_entry_at(image_id) {
    Some(entry) => entry.height
    None => 0
  }
}

///|
pub fn source_image_pixel_channel(
  image_id : Int32,
  x : Int32,
  y : Int32,
  channel_index : Int32,
) -> Int32 {
  if channel_index < 0 || channel_index > 3 {
    return -1
  }
  match source_image_cache_entry_at(image_id) {
    Some(entry) =>
      if x < 0 || y < 0 || x >= entry.width || y >= entry.height {
        -1
      } else {
        let base = (y * entry.width + x) * 4
        let offset = base + channel_index
        if offset < 0 || offset >= entry.pixels_rgba8.length() {
          -1
        } else {
          entry.pixels_rgba8[offset]
        }
      }
    None => -1
  }
}
