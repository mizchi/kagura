///|
#derive(Eq, FromJson, ToJson)
priv enum Shape {
  Slash
  Rays
  Ring
  Cloud
  Bolt
  Star
  Seal
}

///|
/// Frames and offsets are integral. Layers are painted back to front.
#derive(Eq, FromJson, ToJson)
priv struct Cell {
  kind : Shape
  color : Int32
  start : Int32
  frames : Int32
  x : Int32
  y : Int32
  angle : Int32
  scale : Int32
  weight : Int32
}

///|
#derive(FromJson, ToJson)
priv struct Project {
  format : String
  fps : Int32
  seed : Int32
  layers : Array[Cell]
}

///|
const Format = "kagura.fx2d.builder/1"

///|
priv suberror ProjectError {
  Invalid(String)
}

///|
fn parse_project(raw : String) -> Project raise {
  let doc : Project = @json.from_json(@json.parse(raw)) catch {
    _ =>
      raise Invalid(
        "FX Builder の編集データ（effect.fx.json）を指定してください",
      )
  }
  guard doc.format == Format else {
    raise Invalid("未対応のプロジェクト形式です")
  }
  guard doc.fps >= 12 && doc.fps <= 60 && doc.seed >= 0 && doc.seed <= 999999 else {
    raise Invalid(
      "fps は 12〜60、シードは 0〜999999 で指定してください",
    )
  }
  guard doc.layers.length() >= 1 && doc.layers.length() <= 8 else {
    raise Invalid("レイヤー数は 1〜8 です")
  }
  for i, layer in doc.layers {
    guard layer.color >= 0 &&
      layer.color <= 0xffffff &&
      layer.start >= 0 &&
      layer.start <= 24 &&
      layer.frames >= 1 &&
      layer.frames <= 32 &&
      layer.x >= -48 &&
      layer.x <= 48 &&
      layer.y >= -48 &&
      layer.y <= 48 &&
      layer.angle >= -180 &&
      layer.angle <= 180 &&
      layer.scale >= 10 &&
      layer.scale <= 160 &&
      layer.weight >= 10 &&
      layer.weight <= 220 else {
      raise Invalid("レイヤー \{i + 1} の値が範囲外です")
    }
  }
  doc
}

///|
/// Keep the compiled recipe opaque to the DOM host.
struct Effect {
  project : Project
  recipe : @fx2d.Recipe
}

///|
fn brush(cell : Cell, seed : Int32, previous : Effect?) -> @fx2d.Brush {
  // Reuse only masks from the preceding edit. Timing and tint are applied
  // by Recipe.sample, so neither affects a mask.
  if previous is Some(old) && old.project.seed == seed {
    for i, other in old.project.layers {
      if cell == { ..other, start: cell.start, color: cell.color, } {
        return old.recipe.layers[i].brush
      }
    }
  }
  // Empty frames are placeholders. Even a fully transparent baked frame
  // retains two rows, so a thumbnail only needs one mask per active cell.
  Flipbook(frames=Array::make(cell.frames, []), pixel=1)
}

///|
fn Effect::prepare(self : Effect, frame? : Int32) -> Unit {
  for i, layer in self.recipe.layers {
    guard layer.brush is Flipbook(frames~, ..) else { continue }
    let cell = self.project.layers[i]
    let (start, end) = match frame {
      Some(t) => (t - cell.start, t - cell.start + 1)
      None => (0, cell.frames)
    }
    for idx in start.max(0)..<end.min(cell.frames) {
      if frames[idx].is_empty() {
        frames[idx] = mask(cell, self.project.seed, idx)
      }
    }
  }
}

///|
fn compile_project(raw : String, previous? : Effect) -> Effect raise {
  let project = parse_project(raw)
  let ms = 1000.0 / project.fps.to_double()
  let layers = project.layers.map(cell => @fx2d.Layer::{
    brush: brush(cell, project.seed, previous),
    clock: Presentation,
    color: cell.color,
    pulse: {
      onset_ms: cell.start.to_double() * ms,
      duration_ms: cell.frames.to_double() * ms,
      sampled_ms: 0,
      samples: [1],
    },
  })
  { project, recipe: { layers, }, }
}

///|
#export_name("createCompiler")
pub fn create_compiler() -> (String, (Effect) -> Unit) -> String {
  let mut previous = None
  fn(raw, accept) {
    let effect = compile_project(raw, previous?) catch {
      Invalid(reason) => return reason
      err => return err.to_string()
    }
    previous = Some(effect)
    accept(effect)
    ""
  }
}

///|
#export_name("projectJSON")
pub fn project_json(effect : Effect) -> String {
  @json.Json(effect.project).stringify()
}

///|
#export_name("recipeJSON")
pub fn recipe_json(effect : Effect) -> String {
  effect.prepare()
  @json.Json(effect.recipe).stringify()
}

///|
/// Preview, thumbnails and the PNG sheet all use the runtime sampler.
#export_name("paint")
pub fn paint(
  effect : Effect,
  frame : Int32,
  rect : (Int32, Int32, Int32, Int32, Double) -> Unit,
) -> Unit {
  effect.prepare(frame~)
  let t = frame.to_double() * 1000 / effect.project.fps.to_double()
  let stamps = effect.recipe.sample(
    { x: 48, y: 48, width: 0, height: 0, angle: 0, },
    presentation_ms=t,
    simulation_ms=t,
  )
  for stamp in stamps {
    rect(
      stamp.x.to_int(),
      stamp.y.to_int(),
      stamp.w.to_int(),
      stamp.color,
      stamp.alpha,
    )
  }
}
