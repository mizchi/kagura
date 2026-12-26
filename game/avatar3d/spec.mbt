///|
/// What a character does in the game. The names are the keys of `motions` in
/// `assets/characters/index.json`, which `just character` writes.
#derive(Eq, Hash, @debug.Debug)
pub(all) enum Motion {
  Idle
  Walk
  Run
  Jump
  Action
}

///|
pub fn Motion::name(self : Motion) -> String {
  match self {
    Idle => "idle"
    Walk => "walk"
    Run => "run"
    Jump => "jump"
    Action => "action"
  }
}

///|
/// One entry of the character list: where the model is, how tall it stands in
/// the game, and which clip of the model plays each motion. `paces` holds the
/// speed a walk or run was recorded at, in body heights per second, for clips
/// that differ from the stock ones. `stand_in` marks a model that only holds the
/// place of a finished one.
pub(all) struct AvatarSpec {
  id : String
  model : String
  height : Double
  motions : Map[Motion, String]
  paces : Map[Motion, Double]
  stand_in : Bool
}

///|
#derive(@debug.Debug)
pub(all) suberror AvatarError {
  AvatarError(String)
}

///|
/// Without it, a log would name the type and not say what is wrong.
pub impl Show for AvatarError with fn output(self, logger) {
  let AvatarError(text) = self
  logger.write_string(text)
}

///|
pub extend AvatarError with Show::{to_string, output}

///|
pub fn parse_character_list(
  source : String,
) -> Array[AvatarSpec] raise AvatarError {
  read_character_list(source).0
}

///|
/// The characters, and the whole document for what else is in it.
fn read_character_list(
  source : String,
) -> (Array[AvatarSpec], Json) raise AvatarError {
  let root = @json.parse(source) catch {
    _ => raise AvatarError("the character list is not JSON")
  }
  guard root is { "version": Number(1.0, ..), "characters": Array(entries), .. } else {
    raise AvatarError("the character list needs version 1 and characters")
  }
  let characters = entries.map(fn(entry) raise AvatarError {
    guard entry
      is {
        "id": String(id),
        "model": String(model),
        "height": Number(height, ..),
        ..
      } &&
      height > 0.0 else {
      raise AvatarError("a character needs id, model and a positive height")
    }
    let motions : Map[Motion, String] = Map([])
    if entry is { "motions": Object(clips), .. } {
      for motion in ([Idle, Walk, Run, Jump, Action] : Array[Motion]) {
        if clips.get(motion.name()) is Some(String(clip)) {
          motions[motion] = clip
        }
      }
    }
    let paces : Map[Motion, Double] = Map([])
    if entry is { "paces": Object(recorded), .. } {
      for motion in ([Walk, Run] : Array[Motion]) {
        if recorded.get(motion.name()) is Some(Number(pace, ..)) && pace > 0.0 {
          paces[motion] = pace
        }
      }
    }
    let stand_in = entry is { "stand_in": True, .. }
    { id, model, height, motions, paces, stand_in, }
  })
  (characters, root)
}
