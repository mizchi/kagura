///|
extern "js" fn js_fetch_bytes(url : String, cb : (Bytes) -> Unit) -> Unit =
  #| (url, cb) => { fetch(url).then(r=>r.arrayBuffer()).then(b=>cb(new Uint8Array(b))); }

///|
/// Decode the base color texture of the GLB's first textured material, at most
/// 1024 px per side. Calls back with a zero size when there is none.
extern "js" fn js_decode_base_color(
  glb : Bytes,
  cb : (Int32, Int32, FixedArray[Int32]) -> Unit,
) -> Unit =
  #| async (glb, cb) => {
  #|   try {
  #|     const view = new DataView(glb.buffer, glb.byteOffset, glb.byteLength);
  #|     const jsonLength = view.getUint32(12, true);
  #|     const doc = JSON.parse(new TextDecoder().decode(glb.subarray(20, 20 + jsonLength)));
  #|     const index = doc.materials?.map(m => m.pbrMetallicRoughness?.baseColorTexture?.index)
  #|       .find(i => i != null);
  #|     const texture = doc.textures?.[index];
  #|     const image = doc.images?.[texture?.extensions?.EXT_texture_webp?.source ?? texture?.source];
  #|     if (image?.bufferView == null) return cb(0, 0, []);
  #|     const range = doc.bufferViews[image.bufferView];
  #|     const start = 28 + jsonLength + (range.byteOffset ?? 0);
  #|     const bitmap = await createImageBitmap(
  #|       new Blob([glb.subarray(start, start + range.byteLength)], { type: image.mimeType }));
  #|     const scale = Math.min(1, 1024 / Math.max(bitmap.width, bitmap.height));
  #|     const w = Math.max(1, Math.round(bitmap.width * scale));
  #|     const h = Math.max(1, Math.round(bitmap.height * scale));
  #|     const context = new OffscreenCanvas(w, h).getContext("2d");
  #|     context.drawImage(bitmap, 0, 0, w, h);
  #|     cb(w, h, Array.from(context.getImageData(0, 0, w, h).data));
  #|   } catch (error) {
  #|     console.warn("base color texture was not decoded:", error);
  #|     cb(0, 0, []);
  #|   }
  #| }

///|
extern "js" fn js_get_query_param(key : String) -> String =
  #| (key) => new URLSearchParams(location.search).get(key) ?? ""

///|
extern "js" fn js_get_query_param_bool(
  key : String,
  default_val : Bool,
) -> Bool =
  #| (key, defaultVal) => {
  #|   const v = new URLSearchParams(location.search).get(key)
  #|   if (v == null) return defaultVal
  #|   return v === "1" || v === "true" || v === "on"
  #| }

///|
/// A query parameter as a number, or `fallback` when absent or malformed.
extern "js" fn js_get_query_number(key : String, fallback : Double) -> Double =
  #| (key, fallback) => { const v = parseFloat(new URLSearchParams(location.search).get(key)); return Number.isFinite(v) ? v : fallback }

///|
fn get_initial_asset_query() -> String {
  js_get_query_param("asset")
}

///|
fn get_initial_hud_enabled() -> Bool {
  js_get_query_param_bool("hud", true)
}

///|
fn start_viewer(
  graph : @scene3d.SceneGraph,
  show_hud : Bool,
  rig : RiggedModel?,
) -> Unit {
  let state = ViewerState::new(
    graph,
    show_hud~,
    yaw=js_get_query_number("yaw", 30.0) * @math.PI / 180.0,
    rig~,
    // `time` holds one pose of the clip, for captures.
    held=js_get_query_number("time", -1.0),
  )
  let prev_x : Ref[Double] = Ref(0.0)
  let prev_y : Ref[Double] = Ref(0.0)
  @engine.run(
    update=fn(input) { state.update(input, prev_x, prev_y) },
    draw=fn(ctx) { state.draw(ctx) },
    width=screen_w,
    height=screen_h,
    title="Fal Trellis Demo",
    canvas="#app",
  )
}

///|
fn main {
  @web_hooks.install("#app")
  let show_hud = get_initial_hud_enabled()
  match sample_asset_source_from_query_param(get_initial_asset_query()) {
    DefaultGlb(path) =>
      js_fetch_bytes(path, fn(data) {
        let (json, buffers) = @gltf.parse_glb(data) catch {
          _ => {
            println("Failed to parse GLB")
            return
          }
        }
        let (graph, skeleton, clips, skin) = @gltf.skinned_scene_from_gltf(
          json, buffers,
        ) catch {
          _ => {
            println("Failed to build scene graph")
            return
          }
        }
        let rig = RiggedModel::load(
          graph,
          skeleton,
          clips,
          skin,
          clip=js_get_query_number("clip", 0.0).to_int(),
        )
        js_decode_base_color(data, fn(width, height, rgba8) {
          if width > 0 {
            @web_hooks.register_source_image_rgba8(
              base_color_image_id,
              width,
              height,
              Array::from_fixed_array(rgba8),
            )
            apply_base_color_texture(graph, base_color_image_id)
          }
          start_viewer(graph, show_hud, rig)
        })
      })
  }
}
