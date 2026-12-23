///|
extern "js" fn js_fetch_bytes(
  url : String,
  done : (Bytes) -> Unit,
  failed : (String) -> Unit,
) -> Unit =
  #| (url, done, failed) => {
  #|   fetch(url).then(async response => {
  #|     if (!response.ok) throw Error(`${response.status}`);
  #|     return new Uint8Array(await response.arrayBuffer());
  #|   }).then(done, error => failed(String(error.message)));
  #| }

///|
/// Tests and `just render` run this file outside a page.
extern "js" fn js_requested_character() -> String =
  #| () => typeof location === "undefined" || !location.search ? "" : new URLSearchParams(location.search).get("character") ?? ""

///|
extern "js" fn js_is_page() -> Bool =
  #| () => typeof document !== "undefined" && typeof fetch === "function" && !globalThis.__kaguraHeadless

///|
fn GameState::load_characters(self : GameState) -> Unit {
  if !js_is_page() {
    return
  }
  js_fetch_bytes(
    "./assets/characters/index.json",
    data => {
      self.use_characters(
        @avatar3d.parse_character_list(@utf8.decode(data)),
        js_requested_character(),
      ) catch {
        error => println("characters were not loaded: \{error}")
      }
    },
    reason => println("characters were not loaded: \{reason}"),
  )
}

///|
fn load_avatar(
  spec : @avatar3d.AvatarSpec,
  image_id : Int32,
  done : (@avatar3d.Avatar) -> Unit,
) -> Unit {
  js_fetch_bytes(
    spec.model,
    data => {
      try {
        let (source, buffers) = @gltf.parse_glb(data)
        guard @gltf.base_color_image(source, buffers) is Some((image, mime)) else {
          done(@avatar3d.Avatar::from_glb(data, spec))
          return
        }
        let avatar = @avatar3d.Avatar::from_glb(data, spec, image_id~)
        @web_hooks.load_source_image(image_id, image, mime, _ => done(avatar))
      } catch {
        error => println("\{spec.id} was not loaded: \{error}")
      }
    },
    reason => println("\{spec.id} was not loaded: \{reason}"),
  )
}
