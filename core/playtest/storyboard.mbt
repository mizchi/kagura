///|
/// The storyboard of a scene: what `storyboard` in a script plays and pictures.
/// It turns the pages like a player who has just read them and has heard their
/// voices to the end, and takes a picture whenever `Director::report` of
/// `kagura_core/cutscene` says `still`.
priv struct Board {
  folder : String
  /// Another storyboard to show next to this one, or "".
  beside : String
  panels : Array[Panel]
  /// What waits for its finished version, as the state lists it.
  mut stand_ins : Array[String]
  /// The same in lines for a replay, which needs no pictures.
  lines : Array[String]
  /// Ticks that are not in `lines` yet.
  mut waited : Int32
  /// Ticks since the scene began, or while waiting for it.
  mut ticks : Int32
  mut began : Bool
  /// The scene was played to its end.
  mut complete : Bool
  /// The page has been read.
  mut turning : Bool
  /// The key that turns it is down.
  mut held : Bool
  /// How often it was pressed since the last picture.
  mut presses : Int32
}

///|
priv struct Panel {
  picture : String
  scene : String
  shot : Double
  /// Who says what, or "".
  by : String
  text : String
  /// What in the line is not finished: "line", "voice name".
  stand_ins : Array[String]
  /// Where the line stands in the scene, or -1.
  step : Double
  ticks : Int32
  /// Whether nothing moved. Otherwise a better picture may follow.
  still : Bool
}

///|
fn Board::new(folder : String, beside : String) -> Board {
  {
    folder,
    beside,
    panels: [],
    stand_ins: [],
    lines: [],
    waited: 0,
    ticks: 0,
    began: false,
    complete: false,
    turning: false,
    held: false,
    presses: 0,
  }
}

///|
/// What the game says about its scene. A game on playkit publishes it by drawing
/// the scene; others put `Director::report` into their state.
fn World::cutscene(self : World) -> Json? {
  match self.source("cutscene") {
    Some(Object(_) as scene) => Some(scene)
    _ =>
      match self.source("state") {
        Some({ "cutscene": Object(_) as scene, .. }) => Some(scene)
        _ => None
      }
  }
}

///|
/// How long to wait for the scene to begin.
let scene_wait : Int32 = 600

///|
/// The page is asked to turn again this often before the script gives up.
let page_turns : Int32 = 10

///|
let page_key : Int32 = 13

///|
/// What follows for the script: another tick, the next line, or its end.
priv enum Take {
  Another
  Over
  Failed(String)
}

///|
fn Board::take(self : Board, world : World, shoot : (String) -> String) -> Take {
  guard world.cutscene() is Some(scene) else {
    return Failed(
      "this game says nothing about scenes. On playkit call Cutscenes::draw, else publish Director::report of kagura_core/cutscene as \"cutscene\" in the state",
    )
  }
  self.ticks += 1
  self.turning = false
  if !flag_field(scene, "playing", false) {
    if self.began {
      // `key enter` in a replay also lets go of the key.
      if self.held {
        return Another
      }
      self.complete = true
      return Over
    }
    return if self.ticks > scene_wait {
      Failed("no scene began within \{scene_wait} ticks")
    } else {
      Another
    }
  }
  if !self.began {
    self.began = true
    self.ticks = 0
  }
  if self.ticks > max_ticks {
    return Failed("the scene is not over after \{max_ticks} ticks")
  }
  let still = flag_field(scene, "still", false)
  guard still || flag_field(scene, "may_end", false) else { return Another }
  let text = text_field(scene, "line")
  let step = if text == "" { -1.0 } else { number_field(scene, "step") }
  let (id, shot) = (text_field(scene, "id"), number_field(scene, "shot"))
  let shown = self.panels.last() is Some(panel) &&
    panel.scene == id &&
    panel.shot == shot &&
    panel.step == step
  let better = shown &&
    still &&
    self.panels.last() is Some({ still: false, .. })
  if better {
    self.panels.pop() |> ignore
  }
  if !shown || better {
    let number = (self.panels.length() + 1).to_string().pad_start(2, '0')
    let picture = "\{self.folder}/\{number}.png"
    let error = shoot(picture)
    if error != "" {
      return Failed(error)
    }
    self.presses = 0
    if world.source("state") is Some({ "stand_ins": Array(names), .. }) {
      self.stand_ins = names.map(plain)
    }
    self.panels.push({
      picture,
      scene: id,
      shot,
      by: text_field(scene, "by"),
      text,
      stand_ins: match scene {
        { "stand_ins": Array(names), .. } => names.map(plain)
        _ => []
      },
      step,
      ticks: self.ticks,
      still,
    })
  }
  self.turning = still &&
    flag_field(scene, "waits", false) &&
    !flag_field(scene, "speaking", false)
  if self.turning && self.presses >= page_turns {
    return Failed("Enter does not turn the page \"\{text}\"")
  }
  Another
}

///|
/// The keys to hold in the coming tick.
fn Board::keys(self : Board) -> Array[Int32] {
  if self.held {
    // The second tick of `key enter`.
    self.held = false
    []
  } else if self.turning {
    self.write_wait()
    self.lines.push("key enter")
    self.held = true
    self.presses += 1
    [page_key]
  } else {
    self.waited += 1
    []
  }
}

///|
fn Board::write_wait(self : Board) -> Unit {
  while self.waited > 0 {
    let ticks = self.waited.min(max_ticks)
    self.lines.push("wait \{ticks}")
    self.waited -= ticks
  }
}

///|
/// Everything done so far, for the history.
fn Board::replay(self : Board) -> Array[String] {
  self.write_wait()
  self.lines
}

///|
fn Board::to_json(self : Board) -> Json {
  let panels = self.panels.map(panel => {
    let json : Json = {
      "picture": panel.picture,
      "scene": panel.scene,
      "shot": panel.shot,
      "by": panel.by,
      "text": panel.text,
      "stand_ins": panel.stand_ins,
      "ticks": panel.ticks,
    }
    json
  })
  // A game need not list its lines itself.
  let stand_ins = self.stand_ins.copy()
  for panel in self.panels {
    for name in panel.stand_ins {
      let name = if name == "line" {
        "\{panel.scene}: \{panel.text}"
      } else {
        name
      }
      if !stand_ins.contains(name) {
        stand_ins.push(name)
      }
    }
  }
  {
    "folder": self.folder,
    "beside": self.beside,
    "complete": self.complete,
    "stand_ins": stand_ins,
    "panels": panels,
  }
}

///|
/// A storyboard of `Playtest::report` in lines for a reader.
fn board_lines(board : Json) -> Array[String] {
  let panels = match board {
    { "panels": Array(panels), .. } => panels
    _ => []
  }
  let folder = text_field(board, "folder")
  let count = "\{panels.length()} pictures"
  let lines = [
    if flag_field(board, "complete", false) {
      "storyboard in \{folder}, \{count}:"
    } else {
      "storyboard for \{folder}, stopped after \{count} and not written:"
    },
  ]
  for panel in panels {
    let (by, text) = (text_field(panel, "by"), text_field(panel, "text"))
    let seconds = round_to(number_field(panel, "ticks") / 60.0, 10.0)
    let said = match (by, text) {
      (_, "") => ""
      ("", text) => ", \{text}"
      (by, text) => ", \{by}: \{text}"
    }
    let unfinished = match panel {
      { "stand_ins": Array([_, ..] as names), .. } =>
        " (stand-in: \{names.map(plain).join(", ")})"
      _ => ""
    }
    lines.push(
      "  \{text_field(panel, "picture")}: \{text_field(panel, "scene")} shot \{number_field(panel, "shot")}, \{seconds} s\{said}\{unfinished}",
    )
  }
  lines
}
