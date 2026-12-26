///|
/// Sounds with these recordings. The device of `listen` plays a recording as the
/// text that is given here.
fn recorded(files : Map[String, String]) -> Sounds {
  let sounds = Sounds::new({ "gate": () => tone(1.0, 1.0, 900.0) })
  sounds.from_files(
    Map(
      [
        listed(
          files
          .keys()
          .map(name => "\"\{name}\": {\"file\": \"\{name}.wav\"}")
          .to_array()
          .join(", "),
        ),
        ..files.keys().map(name => ("\{name}.wav", recording(1000))),
      ],
    ),
  )
  for name, text in files {
    if sounds.files.get(name) is Some(file) {
      decoded(file.id, text)
    }
  }
  sounds
}

///|
extern "js" fn decoded(file : Int32, text : String) -> Unit =
  #| (file, text) => { (globalThis.__playkitRecordings ??= new Map()).set(file, text); }

///|
fn speaking(
  sounds : Sounds,
  scene : @cutscene.Cutscene[Unit],
) -> Runner[Stagehand] {
  let game : Stagehand = {
    cutscenes: Cutscenes::new(sounds~),
    log: [],
    walked: 0.0,
    held: 0,
  }
  game.cutscenes.play(scene)
  Runner::new(game, 960, 540)
}

///|
test "a file takes the place of the sound, under the same name" {
  listen()
  take_heard() |> ignore
  recorded(Map([])).play("gate")
  assert_eq(heard(), "left 1, cut ")
  assert_eq(take_heard(), "[\"gate\"]")
  recorded({ "gate": "creak" }).play("gate")
  assert_eq(heard(), "left 1 creak, cut ")
  assert_eq(take_heard(), "[\"gate\"]")
  tone(2.0, 2.0, 900.0)
  assert_eq(take_heard(), "[\"tone\"]")
  stop_listening()
}

///|
test "turning the page stops its voice, and lets one that is over ring out" {
  listen()
  let sounds = recorded({ "a": "hello", "b": "bye", "gate": "creak" })
  let runner = speaking(
    sounds,
    scene()
    ..cue(() => sounds.play("gate"))
    ..line("一", voice="a")
    ..line("二", voice="b")
    ..cue(() => sounds.play("gate"))
    ..wait(90),
  )
  runner.act(["wait 10"]) |> ignore
  assert_eq(heard(), "left creak hello, cut ")
  runner.act(["key enter", "wait 1"]) |> ignore
  assert_eq(heard(), "left creak bye, cut hello")
  runner.act(["wait 60"]) |> ignore
  pass(1.0)
  runner.act(["key enter", "wait 5"]) |> ignore
  assert_eq(heard(), "left creak bye creak, cut hello")
  // The gate still sounds, and belongs to the scene.
  runner.act(["hold escape 40"]) |> ignore
  assert_eq(heard(), "left creak bye, cut hello creak")
  stop_listening()
}

///|
test "muting stops what sounds" {
  listen()
  let sounds = recorded({ "a": "hello" })
  sounds.play("a")
  toggle_mute()
  sounds.play("a")
  assert_eq(heard(), "left , cut hello")
  toggle_mute()
  sounds.play("a")
  assert_eq(heard(), "left hello, cut hello")
  stop_listening()
}

///|
test "a voice speaks for as long as it is heard, not for as many steps" {
  let mut now = 5000.0
  @runtime.set_runtime_clock_provider(() => now)
  let sounds = recorded({ "a": "hello" })
  // Nobody listens: only the steps count.
  sounds.say("a")
  assert_false(sounds.speaks())
  listen()
  sounds.say("a")
  assert_true(sounds.speaks())
  pass(0.9)
  assert_true(sounds.speaks())
  pass(0.2)
  assert_false(sounds.speaks())
  sounds.say("a")
  assert_true(sounds.speaks())
  sounds.say("")
  assert_false(sounds.speaks())
  // The page has stopped its sound, and never tells that this one is over.
  sounds.say("a")
  now += 5000.0
  assert_false(sounds.speaks())
  // Muted in the middle of it, and before it.
  sounds.say("a")
  toggle_mute()
  pass(0.1)
  assert_false(sounds.speaks())
  sounds.say("a")
  assert_false(sounds.speaks())
  toggle_mute()
  // A script takes over the page while it is heard.
  sounds.say("a")
  assert_true(sounds.speaks())
  wait_for_script()
  assert_false(sounds.speaks())
  stop_listening()
  @runtime.reset_runtime_clock_provider()
}

///|
test "a sound can be stopped by its name" {
  listen()
  let sounds = recorded({ "a": "hello", "b": "bye" })
  sounds.play("a")
  sounds.play("b")
  sounds.play("a")
  sounds.play("gate")
  sounds.stop("a")
  sounds.stop("nobody")
  assert_eq(heard(), "left bye 1, cut hello hello")
  sounds.stop("gate")
  assert_eq(heard(), "left bye, cut hello hello 1")
  stop_listening()
}
