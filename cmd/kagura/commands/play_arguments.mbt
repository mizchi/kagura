///|
#derive(Eq, Debug)
pub(all) struct PlayOptions {
  project : String?
  lines : Array[String]
  seed : Int32
  start : String?
  store : String?
  browser : Bool
  url : String?
  build : Bool
}

///|
/// Script lines are told from the project by their space: a line is a verb and
/// what it acts on, except for the two that press and release the button.
fn parse_play_args(args : Array[String]) -> Result[Command, String] {
  let mut project : String? = None
  let lines : Array[String] = []
  let values : Map[String, String] = Map([])
  let switches : Array[String] = []
  let mut index = 1
  while index < args.length() {
    let arg = args[index]
    index += 1
    match arg {
      "--help" | "-h" => return Ok(Help(Some("play")))
      "--browser" | "--no-build" => {
        if switches.contains(arg) {
          return Err("Duplicate option: \{arg}")
        }
        switches.push(arg)
      }
      "--seed" | "--start" | "--store" | "--url" => {
        if index >= args.length() ||
          args[index].is_empty() ||
          args[index].has_prefix("--") {
          return Err("Missing value for \{arg}")
        }
        if values.contains(arg) {
          return Err("Duplicate option: \{arg}")
        }
        values[arg] = args[index]
        index += 1
      }
      _ =>
        if arg.has_prefix("-") {
          return Err("Unknown play option: \{arg}")
        } else if arg.trim().contains(" ") || arg is ("press" | "release") {
          lines.push(arg.trim().to_owned())
        } else if project is Some(_) || arg.is_empty() {
          return Err(
            "Specify one project, not also \{arg}. A script line looks like \"click start\"",
          )
        } else {
          project = Some(arg)
        }
    }
  }
  let seed = match values.get("--seed") {
    None => 1
    Some(text) =>
      match bounded_integer(text, 1, 2147483647) {
        Some(seed) => seed
        None => return Err("--seed must be a positive integer")
      }
  }
  let url = values.get("--url")
  if url is Some(url) &&
    !url.has_prefix("http://") &&
    !url.has_prefix("https://") {
    return Err("URL must use http:// or https://")
  }
  Ok(
    Play({
      project,
      lines,
      seed,
      start: values.get("--start"),
      store: values.get("--store"),
      browser: switches.contains("--browser") || url is Some(_),
      url,
      build: !switches.contains("--no-build"),
    }),
  )
}

///|
fn play_request(options : PlayOptions) -> Json {
  {
    "ok": true,
    "command": "play",
    "project": optional_json(options.project),
    "lines": Json::array(options.lines.map(line => Json(line))),
    "seed": Json(options.seed),
    "start": optional_json(options.start),
    "store": optional_json(options.store),
    "browser": Json(options.browser),
    "url": optional_json(options.url),
    "build": Json(options.build),
  }
}
