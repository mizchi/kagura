///|
/// `kagura play [project] [line]...`. The game runs in the Node host; this only
/// validates the command line. The project can be left out.
#derive(Eq, Debug)
pub(all) struct PlayOptions {
  project : String?
  /// Script lines in the language of `core/playtest`.
  script : Array[String]
  file : String?
  exact : Bool
  seed : Int32?
  width : Int32?
  height : Int32?
  initial_state : String?
  screenshot : String?
  /// `source` or `source:path`.
  observe : String?
  save : String?
  /// Saved data to begin with, and to write back.
  store : String?
  /// Play in Chromium: a page of the project's own server, or `url`.
  browser : Bool
  url : String?
  build : Bool
  json : Bool
}

///|
let observed_sources : Array[String] = ["ui", "state", "scene", "fields"]

///|
fn split_observe(text : String) -> (String, String) {
  match text.find(":") {
    Some(index) => (text[:index].to_owned(), text[index + 1:].to_owned())
    None => (text, "")
  }
}

///|
fn parse_play_args(args : Array[String]) -> Result[Command, String] {
  let positional = []
  let values : Map[String, String] = Map([])
  let flags = []
  let mut index = 1
  let mut only_positional = false
  while index < args.length() {
    let arg = args[index]
    index += 1
    if only_positional || !arg.has_prefix("-") {
      positional.push(arg)
      continue
    }
    match arg {
      "--" => only_positional = true
      "--help" | "-h" => return Ok(Help(Some("play")))
      "--exact" | "--no-build" | "--json" | "--browser" => flags.push(arg)
      "--file"
      | "--seed"
      | "--width"
      | "--height"
      | "--initial-state"
      | "--screenshot"
      | "--observe"
      | "--save"
      | "--store"
      | "--url" => {
        if values.contains(arg) {
          return Err("Duplicate option: \{arg}")
        }
        if index >= args.length() || args[index].is_empty() {
          return Err("Missing value for \{arg}")
        }
        values[arg] = args[index]
        index += 1
      }
      _ => return Err("Unknown play option: \{arg}")
    }
  }
  fn integer(
    name : String,
    low : Int32,
    high : Int32,
  ) -> Result[Int32?, String] {
    guard values.get(name) is Some(text) else { return Ok(None) }
    let value = Some(@string.parse_int(text)) catch { _ => None }
    match value {
      Some(value) if value >= low && value <= high => Ok(Some(value))
      _ => Err("\{name} must be an integer from \{low} to \{high}")
    }
  }

  let seed = match integer("--seed", -2147483648, 2147483647) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let width = match integer("--width", 1, 8192) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let height = match integer("--height", 1, 8192) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let file = values.get("--file")
  if file is Some(_) {
    if !positional.is_empty() {
      return Err("--file already names the project and the script")
    }
    for
      name in [
        "--seed", "--width", "--height", "--initial-state", "--save", "--store",
      ] {
      if values.contains(name) {
        return Err("\{name} cannot be used with --file")
      }
    }
  } else if flags.contains("--exact") {
    return Err("--exact needs --file")
  }
  if values.get("--observe") is Some(text) &&
    !observed_sources.contains(split_observe(text).0) {
    return Err("--observe takes ui, state, scene or fields, or source:path")
  }
  // A command and what it acts on: a line, when no project was named before it.
  let first_line = if positional is [first, ..] &&
    first.contains(" ") &&
    @playtest.is_script_line(first) {
    0
  } else {
    1
  }
  let script = positional.iter().drop(first_line).to_array()
  if values.contains("--save") {
    if script.is_empty() {
      return Err("--save needs script lines to save")
    }
    if values.contains("--store") {
      return Err(
        "--save cannot be used with --store: a test begins without saved data",
      )
    }
  }
  let url = values.get("--url")
  if url is Some(url) &&
    !url.has_prefix("http://") &&
    !url.has_prefix("https://") {
    return Err("--url must begin with http:// or https://")
  }
  let browser = flags.contains("--browser") || url is Some(_)
  if browser {
    for name in ["--file", "--width", "--height", "--observe", "--save"] {
      if values.contains(name) {
        return Err("\{name} cannot be used in a browser")
      }
    }
  }
  Ok(
    Play({
      project: if first_line == 0 {
        None
      } else {
        positional.get(0)
      },
      script,
      file,
      exact: flags.contains("--exact"),
      seed,
      width,
      height,
      initial_state: values.get("--initial-state"),
      screenshot: values.get("--screenshot"),
      observe: values.get("--observe"),
      save: values.get("--save"),
      store: values.get("--store"),
      browser,
      url,
      build: !flags.contains("--no-build"),
      json: flags.contains("--json"),
    }),
  )
}

///|
fn play_request(options : PlayOptions) -> Json {
  let observe : Json = match options.observe {
    Some(text) => {
      let (source, path) = split_observe(text)
      { "source": source, "path": path }
    }
    None => null
  }
  {
    "ok": true,
    "command": "play",
    "project": optional_json(options.project),
    "script": Json(options.script),
    "file": optional_json(options.file),
    "exact": Json(options.exact),
    "seed": optional_json(options.seed),
    "width": optional_json(options.width),
    "height": optional_json(options.height),
    "initialState": optional_json(options.initial_state),
    "screenshot": optional_json(options.screenshot),
    "observe": observe,
    "save": optional_json(options.save),
    "store": optional_json(options.store),
    "browser": Json(options.browser),
    "url": optional_json(options.url),
    "build": Json(options.build),
    "json": Json(options.json),
  }
}
