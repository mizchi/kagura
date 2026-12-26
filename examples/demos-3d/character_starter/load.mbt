///|
/// Textures of the models are numbered from here.
let model_image : Int32 = 700

///|
/// `?character=knight` lets another character of the list play the player.
extern "js" fn js_requested_character() -> String =
  #| () => new URLSearchParams(globalThis.location?.search ?? "").get("character") ?? ""

///|
fn fetch_file(url : String, done : (Bytes) -> Unit raise) -> Unit {
  @fetch.fetch_bytes(url, data => {
    match data {
      Some(data) =>
        done(data) catch {
          error => println("\{url} could not be used: \{error}")
        }
      None => println("\{url} could not be loaded")
    }
  })
}

///|
/// The cast, the shared motions and then the models. Everyone is a block until
/// their model is there, and stays one when it cannot be read.
fn Game::load(self : Game) -> Unit {
  self.sounds.load()
  fetch_file("./assets/characters/index.json", fn(list) raise {
    let list = @utf8.decode(list)
    let characters = @avatar3d.parse_character_list(list)
    let wanted = js_requested_character()
    let cast = @avatar3d.parse_cast(list).map(role => {
      match characters.iter().find_first(spec => spec.id == wanted) {
        Some(spec) if role.name == "player" =>
          { ..role, character: Some(spec), }
        _ => role
      }
    })
    for role in cast {
      self.enter(role, role.block())
    }
    for actor in self.actors() {
      if actor.avatar is None {
        println("\{actor.name} is missing from the cast")
      }
    }
    fetch_file("./assets/characters/motions.glb", fn(motions) raise {
      let library = @avatar3d.MotionLibrary::from_glb(motions)
      for i, spec in characters {
        let roles = cast.filter(role => {
          role.character.map(character => character.id) == Some(spec.id)
        })
        if !roles.is_empty() {
          load_model(spec, library, model_image + i, model => {
            for role in roles {
              self.enter(role, role.dress(model))
            }
          })
        }
      }
    })
  })
}

///|
/// One model can play several parts, in other sizes and colours.
fn load_model(
  spec : @avatar3d.AvatarSpec,
  library : @avatar3d.MotionLibrary,
  image_id : Int32,
  done : (@avatar3d.Avatar) -> Unit,
) -> Unit {
  fetch_file(spec.model, fn(data) raise {
    let model = @avatar3d.Avatar::from_glb(data, spec, library~, image_id~)
    let (source, buffers) = @gltf.parse_glb(data)
    match @gltf.base_color_image(source, buffers) {
      Some((image, mime)) =>
        @web_hooks.load_source_image(image_id, image, mime, _ => done(model))
      None => done(model)
    }
  })
}

///|
fn Game::enter(
  self : Game,
  role : @avatar3d.Role,
  avatar : @avatar3d.Avatar,
) -> Unit {
  for actor in self.actors() {
    if actor.name == role.name {
      actor.wear(avatar)
    }
  }
}
