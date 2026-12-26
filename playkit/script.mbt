///|
/// Play a script inside the game, in the language of `kagura play`
/// (`core/playtest`). `kagura play` itself steps the game from outside; this is
/// for tests, for the tools that draw one frame, and for a page in a browser.
///
/// One line per call, so that a tool that counts frames can count lines. Once
/// they are over, time goes on. The script ends at the first line that fails:
/// what follows would act on another screen than its writer had in mind.
fn[G : Game] Runner::follow(
  self : Runner[G],
  script : FixedArray[String],
  line : Int32,
) -> Int32 {
  if line >= script.length() {
    self.step()
    return line
  }
  let problem = self.obey(script[line])
  if problem != "" {
    report_script_error("line \{line + 1} (\{script[line]}): \{problem}")
    return script.length()
  }
  line + 1
}

///|
/// Play one line. Returns what went wrong, or "". A press that the game does not
/// take, such as one on a disabled button, is wrong here: a test means it. No
/// picture is taken, so a `shot` does nothing and a `storyboard` plays its scene.
fn[G : Game] Runner::obey(self : Runner[G], line : String) -> String {
  self.playtest.begin([line])
  self.proceed() |> ignore
  while self.waiting is Some(_) {
    self.proceed() |> ignore
  }
  match self.playtest.problem() {
    Some(problem) => problem.message
    None => self.playtest.notes().join("; ")
  }
}

///|
/// Play until the script is over or wants pictures, and return their names. Only
/// the page can take one, so the game waits there and goes on with the next call.
fn[G : Game] Runner::proceed(self : Runner[G]) -> Array[String] {
  let shots : Array[String] = []
  let hands : @playtest.Hands = {
    edit: (_, _, _) => {
      "a playkit game has no fields to set. Change its state in a test"
    },
    shoot: file => {
      shots.push(file)
      ""
    },
  }
  if self.waiting is Some(input) {
    self.waiting = None
    self.take(input)
    self.step()
  }
  let world = () => @playtest.World::new(source => self.read(source))
  while self.playtest.advance(world(), hands) is Some(input) {
    if !shots.is_empty() {
      self.waiting = Some(input)
      break
    }
    self.take(input)
    self.step()
  }
  shots
}

///|
/// Begin a script for a page. A tool may ask for the page before the first step,
/// and `kagura play` starts with one that has no input, so this does too.
fn[G : Game] Runner::begin(self : Runner[G], lines : Array[String]) -> Unit {
  if self.tick == 0 {
    self.step()
  }
  self.waiting = None
  self.playtest.begin(
    lines,
    world=@playtest.World::new(source => self.read(source)),
  )
}

///|
/// Go on with the script: the pictures to take now, and the report once it is over.
fn[G : Game] Runner::play_on(self : Runner[G]) -> Json {
  let shots = Json(self.proceed())
  let report = if self.waiting is None {
    self.playtest.report(@playtest.World::new(source => self.read(source)))
  } else {
    null
  }
  { "shots": shots, "report": report }
}

///|
fn[G] Runner::take(self : Runner[G], input : @playtest.Input) -> Unit {
  self.x = input.x
  self.y = input.y
  self.pressed = input.down && !self.down
  self.released = !input.down && self.down
  self.down = input.down
  let held = input.keys.filter_map(key_from_code)
  self.fresh = held.filter(key => !self.held.contains(key))
  self.held = held
}

///|
/// JSON text of what a playtest asks for.
fn[G : Game] Runner::read(self : Runner[G], source : String) -> String {
  match source {
    "ui" => self.current().ui_snapshot(self.title).to_json()
    "state" => self.game.snapshot()
    "tick" => self.tick.to_string()
    "viewport" => Json([self.width, self.height]).stringify()
    "passing" => Json(self.current().passing).stringify()
    "problems" => Json(self.current().problems()).stringify()
    "sounds" => take_heard()
    "cutscene" => (self.current().scene)().stringify()
    _ => ""
  }
}
