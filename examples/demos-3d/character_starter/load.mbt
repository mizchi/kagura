///|
let model_image : Int32 = 700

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
/// Tests and `just render` run the game outside a page.
extern "js" fn js_is_page() -> Bool =
  #| () => typeof document !== "undefined" && typeof fetch === "function" && !globalThis.__kaguraHeadless

///|
/// `?character=knight` picks another entry of the character list.
extern "js" fn js_requested_character() -> String =
  #| () => new URLSearchParams(location.search).get("character") ?? ""

///|
fn fetch_file(url : String, done : (Bytes) -> Unit raise) -> Unit {
  js_fetch_bytes(
    url,
    data => {
      done(data) catch {
        error => println("\{url} could not be used: \{error}")
      }
    },
    reason => println("\{url} could not be loaded: \{reason}"),
  )
}

///|
/// The shared motions, the character list and then the model.
fn Game::load(self : Game) -> Unit {
  if !js_is_page() {
    return
  }
  fetch_file("./assets/characters/motions.glb", fn(motions) raise {
    let library = @avatar3d.MotionLibrary::from_glb(motions)
    fetch_file("./assets/characters/index.json", fn(list) raise {
      let specs = @avatar3d.parse_character_list(@utf8.decode(list))
      let wanted = js_requested_character()
      let spec = match specs.iter().find_first(spec => spec.id == wanted) {
        Some(spec) => spec
        None => specs[0]
      }
      fetch_file(spec.model, fn(model) raise {
        let avatar = @avatar3d.Avatar::from_glb(
          model,
          spec,
          library~,
          image_id=model_image,
        )
        let (source, buffers) = @gltf.parse_glb(model)
        // The mannequin is white, so a colour paints it; others have their own.
        let paint = if spec.id == "mannequin" {
          rgb(0.45, 0.75, 1.0)
        } else {
          rgb(1.0, 1.0, 1.0)
        }
        match @gltf.base_color_image(source, buffers) {
          Some((image, mime)) =>
            @web_hooks.load_source_image(model_image, image, mime, _ => {
              self.cast(avatar, paint)
            })
          None => self.cast(avatar, paint)
        }
      })
    })
  })
}

///|
/// One model plays everyone, in other colours and sizes.
fn Game::cast(
  self : Game,
  avatar : @avatar3d.Avatar,
  paint : @math3d.Vec4,
) -> Unit {
  let height = avatar.height()
  self.player.avatar = Some(avatar.variant(color=paint))
  self.rival.avatar = Some(
    avatar.variant(height=height * 1.12, color=rgb(1.0, 0.45, 0.4)),
  )
  self.coach.avatar = Some(
    avatar.variant(height=height * 0.92, color=rgb(0.95, 0.85, 0.45)),
  )
  let towards = @math3d.Vec3::unit_z()
  if self.player.avatar is Some(player) {
    player.face(towards.negate())
  }
  if self.rival.avatar is Some(rival) {
    rival.face(towards)
  }
  if self.coach.avatar is Some(coach) {
    coach.face(self.player.position.sub(self.coach.position))
    ignore(coach.play("talk", playback=Loop))
  }
}
