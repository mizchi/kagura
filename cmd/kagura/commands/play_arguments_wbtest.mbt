///|
fn play(args : Array[String]) -> Result[PlayOptions, String] {
  match parse_args(["play", ..args]) {
    Ok(Play(options)) => Ok(options)
    Ok(_) => Err("not play")
    Err(message) => Err(message)
  }
}

///|
test "the first word is the project, the rest are script lines" {
  guard play(["ui_demo", "click start", "key left", "--seed", "-3", "--json"])
    is Ok(options) else {
    fail("refused")
  }
  assert_eq(options.project, Some("ui_demo"))
  assert_eq(options.script, ["click start", "key left"])
  assert_eq(options.seed, Some(-3))
  assert_true(options.build && options.json && !options.exact)
  assert_eq(
    play([]).map(options => (options.project, options.script)),
    Ok((None, [])),
  )
}

///|
test "a line can come first when it cannot be a project" {
  assert_eq(
    play(["click start", "shot a.png"]).map(options => {
      (options.project, options.script)
    }),
    Ok((None, ["click start", "shot a.png"])),
  )
  assert_eq(
    play(["./click start", "key a"]).map(options => options.project),
    Ok(Some("./click start")),
  )
}

///|
test "a browser plays the lines and nothing that needs the paused game" {
  assert_eq(
    play(["key a", "--url", "http://127.0.0.1:1/"]).map(options => {
      (options.browser, options.url)
    }),
    Ok((true, Some("http://127.0.0.1:1/"))),
  )
  assert_eq(
    play(["key a", "--browser", "--save", "a.json"]).map(_ => ()),
    Err("--save cannot be used in a browser"),
  )
  assert_eq(
    play(["key a", "--store", "s.json", "--save", "a.json"]).map(_ => ()),
    Err("--save cannot be used with --store: a test begins without saved data"),
  )
  assert_eq(
    play(["--url", "localhost"]).map(_ => ()),
    Err("--url must begin with http:// or https://"),
  )
}

///|
test "a file brings its own project, seed and script" {
  assert_eq(
    play(["--file", "a.json", "--exact"]).map(options => {
      (options.file, options.exact)
    }),
    Ok((Some("a.json"), true)),
  )
  assert_eq(
    play(["--file", "a.json", "ui_demo"]).map(_ => ()),
    Err("--file already names the project and the script"),
  )
  assert_eq(
    play(["--file", "a.json", "--seed", "2"]).map(_ => ()),
    Err("--seed cannot be used with --file"),
  )
  assert_eq(play(["--exact"]).map(_ => ()), Err("--exact needs --file"))
}

///|
test "bad values name the option" {
  assert_eq(
    play(["--width", "0"]).map(_ => ()),
    Err("--width must be an integer from 1 to 8192"),
  )
  assert_eq(play(["--save"]).map(_ => ()), Err("Missing value for --save"))
  assert_eq(
    play([".", "--save", "a.json"]).map(_ => ()),
    Err("--save needs script lines to save"),
  )
  assert_eq(
    play(["--observe", "log"]).map(_ => ()),
    Err("--observe takes ui, state, scene or fields, or source:path"),
  )
  assert_eq(play(["--fast"]).map(_ => ()), Err("Unknown play option: --fast"))
  assert_eq(parse_args(["mcp", "here"]), Err("mcp takes no arguments"))
  assert_eq(parse_args(["mcp"]), Ok(Mcp))
}

///|
test "the request splits what to observe" {
  let reply = @json.parse(parse_cli(["play", "--observe", "state:player.hp"]))
  assert_true(
    reply
    is {
      "command": "play",
      "observe": { "source": "state", "path": "player.hp", .. },
      "project": Null,
      "seed": Null,
      ..
    },
  )
}
