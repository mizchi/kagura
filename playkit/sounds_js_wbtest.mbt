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
    ..wait(90),
  )
  runner.act(["wait 10"]) |> ignore
  assert_eq(heard(), "left creak hello, cut ")
  runner.act(["key enter", "wait 1"]) |> ignore
  assert_eq(heard(), "left creak bye, cut hello")
  runner.act(["wait 60", "key enter", "wait 5"]) |> ignore
  assert_eq(heard(), "left creak bye, cut hello")
  // The gate still sounds, and belongs to the scene.
  runner.act(["hold escape 40"]) |> ignore
  assert_eq(heard(), "left , cut creak hello bye")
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
  sounds.say("a")
  // Nobody listens: only the steps count.
  assert_false(sounds.speaks())
  if sounds.files.get("a") is Some(file) {
    sounds.files["a"] = { ..file, heard_ms: 1000.0, }
  }
  sounds.say("a")
  now += 999.0
  assert_true(sounds.speaks())
  now += 1.0
  assert_false(sounds.speaks())
  sounds.say("a")
  assert_true(sounds.speaks())
  sounds.say("")
  assert_false(sounds.speaks())
  @runtime.reset_runtime_clock_provider()
}
