///|
extern "js" fn js_fetch_bytes(url : String, cb : (Bytes) -> Unit) -> Unit =
  #| (url, cb) => { fetch(url).then(r=>r.arrayBuffer()).then(b=>cb(new Uint8Array(b))); }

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
    updates_per_second=60,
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
        let start = (textured : Bool) => {
          if textured {
            apply_base_color_texture(graph, base_color_image_id)
          }
          start_viewer(graph, show_hud, rig)
        }
        match (@gltf.base_color_image(json, buffers) catch { _ => None }) {
          Some((image, mime)) =>
            @web_hooks.load_source_image(
              base_color_image_id, image, mime, start,
            )
          None => start(false)
        }
      })
  }
}
