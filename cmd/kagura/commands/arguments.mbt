///|
/// Pure command contract. Filesystem discovery and process ownership belong to
/// the Node host, so parsing is testable without a compiler, Vite, or a browser.
#derive(Eq, Debug)
pub enum Command {
  Help(String?)
  Dev(String?, Int32?, String)
  Build(String?, String?)
  Studio(Int32?, String)
  NewWeb(String, template~ : String, link~ : String?)
  NewStarter(String, link~ : String?)
  NewFactory(String, String)
  Capture(BrowserOptions)
  Profile(BrowserOptions)
  Scene3D(Scene3DOptions)
  Play(PlayOptions)
  Mcp
}

///|
fn known_command(name : String) -> Bool {
  name == "dev" ||
  name == "play" ||
  name == "build" ||
  name == "studio" ||
  name == "new" ||
  name == "capture" ||
  name == "profile" ||
  name == "scene3d" ||
  name == "play" ||
  name == "mcp"
}

///|
fn parse_port(value : String) -> Int32? {
  if value.is_empty() {
    return None
  }
  let mut port = 0
  for ch in value {
    if ch < '0' || ch > '9' {
      return None
    }
    port = port * 10 + ch.to_int() - '0'.to_int()
    // Bound each step, including inputs too large for an Int.
    if port > 65535 {
      return None
    }
  }
  if port == 0 {
    None
  } else {
    Some(port)
  }
}

///|
pub fn parse_args(args : Array[String]) -> Result[Command, String] {
  if args.is_empty() || args == ["--help"] || args == ["-h"] || args == ["help"] {
    return Ok(Help(None))
  }
  if args.length() == 2 && args[0] == "help" && known_command(args[1]) {
    return Ok(Help(Some(args[1])))
  }
  let command = args[0]
  if !known_command(command) {
    return Err("Unknown command: \{command}")
  }
  if command == "capture" || command == "profile" {
    return parse_browser_args(args)
  }
  if command == "scene3d" {
    return parse_scene3d_args(args)
  }
  if command == "play" {
    return parse_play_args(args)
  }
  if command == "mcp" {
    return match args {
      ["mcp"] => Ok(Mcp)
      ["mcp", "--help" | "-h"] => Ok(Help(Some(command)))
      _ => Err("mcp takes no arguments")
    }
  }
  let mut project : String? = None
  let mut port : Int32? = None
  let mut host : String? = None
  let mut out_dir : String? = None
  let mut positional = false
  let mut factory : String? = None
  let mut template : String? = None
  let mut link : String? = None
  let mut web = false
  let mut starter = false
  let mut index = 1
  while index < args.length() {
    let argument = args[index]
    index += 1
    if !positional && (argument == "--help" || argument == "-h") {
      return Ok(Help(Some(command)))
    }
    if !positional && argument == "--" {
      positional = true
      continue
    }
    if !positional && argument.has_prefix("-") {
      if argument == "--web" {
        if command != "new" || web {
          return Err("--web is only supported once by new")
        }
        web = true
        continue
      }
      if argument == "--3d" {
        if command != "new" || starter {
          return Err("--3d is only supported once by new")
        }
        starter = true
        continue
      }
      if command == "new" && argument == "--factory" {
        if factory is Some(_) ||
          index >= args.length() ||
          args[index].is_empty() ||
          args[index].has_prefix("-") {
          return Err("Specify --factory once with guard or a kit directory")
        }
        factory = Some(args[index])
        index += 1
        continue
      }
      if command == "new" && (argument == "--template" || argument == "--link") {
        if index >= args.length() ||
          args[index].is_empty() ||
          args[index].has_prefix("-") {
          return Err("Missing value for \{argument}")
        }
        let value = args[index]
        index += 1
        if (if argument == "--link" { link } else { template }) is Some(_) {
          return Err("Duplicate option: \{argument}")
        }
        if argument == "--link" {
          link = Some(value)
        } else if value == "2d" || value == "3d" {
          template = Some(value)
        } else {
          return Err("--template must be 2d or 3d")
        }
        continue
      }
      if command == "new" {
        return Err("Unknown new option: \{argument}")
      }
      if argument != "--port" && argument != "--host" && argument != "--out-dir" {
        return Err("Unknown option: \{argument}")
      }
      if (argument == "--out-dir") != (command == "build") {
        return Err("\{argument} is not supported by \{command}")
      }
      if index >= args.length() ||
        args[index].is_empty() ||
        args[index].has_prefix("--") {
        return Err("Missing value for \{argument}")
      }
      let value = args[index]
      index += 1
      match argument {
        "--port" => {
          if port is Some(_) {
            return Err("Duplicate option: --port")
          }
          port = parse_port(value)
          if port is None {
            return Err("--port must be an integer from 1 to 65535")
          }
        }
        "--host" => {
          if host is Some(_) {
            return Err("Duplicate option: --host")
          }
          host = Some(value)
        }
        _ => {
          if out_dir is Some(_) {
            return Err("Duplicate option: --out-dir")
          }
          out_dir = Some(value)
        }
      }
    } else {
      if command == "studio" {
        return Err("studio does not take a project argument")
      }
      if project is Some(_) || argument.is_empty() {
        return Err("Specify one project")
      }
      project = Some(argument)
    }
  }
  if command == "new" {
    let directory = project.unwrap_or(".")
    return if starter {
      if factory is Some(_) || template is Some(_) {
        Err("--3d brings its own game; drop --template and --factory")
      } else {
        Ok(NewStarter(directory, link~))
      }
    } else if web {
      match factory {
        Some(_) if template is Some(_) || link is Some(_) =>
          Err("--factory brings its own game; drop --template and --link")
        Some(kit) => Ok(NewFactory(directory, kit))
        None => Ok(NewWeb(directory, template=template.unwrap_or("2d"), link~))
      }
    } else {
      Err("Specify a template: kagura new [directory] --web or --3d")
    }
  }
  Ok(
    match command {
      "dev" => Dev(project, port, host.unwrap_or("127.0.0.1"))
      "build" => Build(project, out_dir)
      _ => Studio(port, host.unwrap_or("127.0.0.1"))
    },
  )
}

///|
/// JSON is the versionable JS boundary; no MoonBit enum representation leaks.
fn[T : ToJson] optional_json(value : T?) -> Json {
  match value {
    Some(value) => value.to_json()
    None => Json::null()
  }
}

///|
#export_name("parseCli")
pub fn parse_cli(args : FixedArray[String]) -> String {
  let reply : Json = match parse_args(Array::from_fixed_array(args)) {
    Err(message) => { "ok": false, "error": Json(message) }
    Ok(Help(command)) =>
      { "ok": true, "command": "help", "topic": optional_json(command) }
    Ok(Dev(project, port, host)) =>
      {
        "ok": true,
        "command": "dev",
        "project": optional_json(project),
        "port": optional_json(port),
        "host": Json(host),
      }
    Ok(Build(project, out_dir)) =>
      {
        "ok": true,
        "command": "build",
        "project": optional_json(project),
        "outDir": optional_json(out_dir),
      }
    Ok(Studio(port, host)) =>
      {
        "ok": true,
        "command": "studio",
        "port": optional_json(port),
        "host": Json(host),
      }
    Ok(NewStarter(directory, link~)) =>
      {
        "ok": true,
        "command": "new",
        "directory": Json(directory),
        "starter": true,
        "link": optional_json(link),
      }
    Ok(NewWeb(directory, template~, link~)) =>
      {
        "ok": true,
        "command": "new",
        "directory": Json(directory),
        "template": Json(template),
        "link": optional_json(link),
      }
    Ok(NewFactory(directory, factory)) =>
      {
        "ok": true,
        "command": "new",
        "directory": Json(directory),
        "factory": Json(factory),
      }
    Ok(Capture(options)) => browser_request("capture", options)
    Ok(Profile(options)) => browser_request("profile", options)
    Ok(Scene3D(options)) => scene3d_request(options)
    Ok(Play(options)) => play_request(options)
    Ok(Mcp) => { "ok": true, "command": "mcp" }
  }
  reply.stringify()
}

///|
#export_name("helpText")
pub fn help_text() -> String {
  let text =
    #|Kagura development tools (Node.js 24+, pnpm, MoonBit)
    #|
    #|Usage:
    #|  kagura new [directory] --web [--template 2d|3d] [--link checkout] [--factory guard|kit-directory]
    #|  kagura new [directory] --3d [--link checkout]
    #|  kagura dev [project] [--port 8080] [--host 127.0.0.1]
    #|  kagura build [project] [--out-dir directory]
    #|  kagura studio [--port 5190] [--host 127.0.0.1]
    #|  kagura capture [url] [--output game.png] [--width 1600] [--height 900] [--headed]
    #|  kagura profile [url] [--out-dir directory] [--samples 240] [--profile-ms 4000] [--target-fps 60]
    #|  kagura scene3d check <snapshot.json> [--allow kind[@path]]... [--tolerance 0.01] [--json]
    #|  kagura scene3d distance <snapshot.json> <path-a> <path-b> [--json]
    #|  kagura scene3d overlaps <snapshot.json> [--tolerance 0.01] [--json]
    #|  kagura scene3d raycast <snapshot.json> --from x,y,z --direction x,y,z [--json]
    #|  kagura play [project] [line]... [--observe source[:path]] [--screenshot frame.png] [--save test.json]
    #|  kagura play --file test.json [--exact]
    #|  kagura play [project] [line]... --browser | --url page
    #|  kagura mcp
    #|  kagura help [new|play|mcp|dev|build|studio|capture|profile|scene3d]
    #|
    #|project: example name or MoonBit project directory; defaults to the current project.
    #|new --web: generate a small finished Web game in an empty directory (default: current directory).
    #|           Read its AGENTS.md first: how to turn it into another game, and which package does what.
    #|           --template 3d starts from a 3D game with physics. --link uses the engine source of a
    #|           Kagura checkout instead of the released packages.
    #|           --factory adds game-specific production pipelines. Run pnpm factory to build them.
    #|           Then: pnpm install, kagura dev.
    #|new --3d: the same with a character that walks, jumps and fights, and with motions
    #|          that other human models can use (CC0). See the README.md it writes.
    #|dev: watch MoonBit sources and serve the game with browser reload.
    #|build: compile a JS release and package a static website in <project>/dist.
    #|       --out-dir is relative to the calling directory.
    #|studio: launch the checkout's editor. Install once: just studio-install.
    #|capture: save only the rendered game surface, including its HUD. Default output: output/game.png.
    #|profile: save summary.json, samples.json and profile.cpuprofile; frame timings precede CPU sampling.
    #|         --width/--height default to 1280/900; --warmup-ms defaults to 1000 (0 allowed).
    #|scene3d: read a 3D scene snapshot (just render writes <example>.scene3d.json) as data.
    #|         check: NaN, non-unit rotations, zero scale, meshes outside the view, overlapping
    #|         subjects; exits 1 unless every finding is allowed (kinds: non_finite,
    #|         unnormalized_rotation, zero_scale, outside_view, overlap). distance: gap between
    #|         two nodes, each with every mesh below it. overlaps: intersecting mesh pairs.
    #|         --tolerance: overlap depth that still counts as resting contact (default 0.01).
    #|         raycast: meshes hit along a ray, nearest first.
    #|play: run a game step by step without a browser, and report what changed. Lines such as
    #|         "click start", "hold right+up 40", "until state score >= 10", "expect ui title exists",
    #|         "shot play.png". A wrong line lists all of them; so does the line help.
    #|         Without lines: what the game shows after its first tick.
    #|         Exits 1 when a line fails. --save writes the script as a test; --exact also compares the
    #|         final frame and state. --observe reads ui, state, scene or fields at the end.
    #|         --initial-state begins at a moment that the game knows by name. --store reads saved data
    #|         from a file and writes it back. Also --seed 1, --width, --height, --no-build and --json.
    #|         --browser plays the same lines in Chromium with WebGPU, and --url on a running page. Both
    #|         are for games made with kagura_playkit.
    #|mcp: the same as tools for an AI agent (Model Context Protocol over stdio).
    #|Browser tools accept --url (default http://localhost:8080/), --timeout 30000 and --headed.
    #|Install browser tools in the calling project: pnpm add -D @playwright/test; pnpm exec playwright install chromium.
    #|PORT supplies the server port when --port is omitted. Ctrl+C stops the server and watchers.
    #|
    #|From this checkout: pnpm kagura dev hacknslash_3d, or just kagura studio.
    #|Install: moon install ./cmd/kagura. A checkout can also be linked with pnpm link --global.
    #|Set KAGURA_ROOT for checkout examples and Studio if the installation source was moved.
  text
}
