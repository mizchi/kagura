///|
/// Put an audio device in the place of the page's that writes down what it is told.
extern "js" fn listen() -> Unit =
  #| () => {
  #|   const heard = [];
  #|   const node = more => ({ connect(next) { this.next = next; return next; }, ...more });
  #|   globalThis.AudioContext = class {
  #|     currentTime = 10;
  #|     state = "running";
  #|     destination = node();
  #|     createGain() {
  #|       const made = node({ gain: { setValueAtTime() {}, exponentialRampToValueAtTime() {}, setTargetAtTime(to) { made.target = to; } } });
  #|       return made;
  #|     }
  #|     createOscillator() {
  #|       const made = node({
  #|         frequency: { setValueAtTime(from) { made.from = from; }, exponentialRampToValueAtTime() {} },
  #|         start() {}, stop(at) { made.end = at; },
  #|       });
  #|       heard.push(made);
  #|       return made;
  #|     }
  #|   };
  #|   globalThis.__playkitTestHeard = heard;
  #|   delete globalThis.__playkitAudio;
  #|   delete globalThis.__playkitNotes;
  #| }

///|
/// The notes since `listen`, by the frequency they begin with: those that were
/// left alone, and those that were faded out and stopped.
extern "js" fn heard() -> String =
  #| () => {
  #|   const names = cut => globalThis.__playkitTestHeard
  #|     .filter(note => (note.next.next.target === 0 && note.end < 10.1) === cut)
  #|     .map(note => note.from).join(" ");
  #|   return `left ${names(false)}, cut ${names(true)}`;
  #| }

///|
extern "js" fn stop_listening() -> Unit =
  #| () => {
  #|   for (const name of ["AudioContext", "__playkitTestHeard", "__playkitAudio", "__playkitNotes"]) delete globalThis[name];
  #| }

///|
/// A note, a melody whose second note is still to come, and one that belongs to
/// what stays true.
fn noisy() -> @cutscene.Cutscene[Unit] {
  scene()
  ..cue(() => tone(100.0, 90.0, 3000.0))
  ..wait(20)
  ..cue(() => {
    tone(200.0, 200.0, 900.0)
    tone(300.0, 300.0, 900.0, delay=900.0)
  })
  ..wait(60)
  ..cue(() => tone(400.0, 400.0, 900.0))
  ..fact(() => tone(500.0, 500.0, 900.0))
}

///|
test "a skip stops what the scene has sounded, and nothing else" {
  listen()
  let runner = acting(noisy())
  // The game's own: before the scene, and during it.
  tone(10.0, 10.0, 3000.0)
  runner.act(["wait 5"]) |> ignore
  tone(20.0, 20.0, 3000.0)
  assert_eq(heard(), "left 10 100 20, cut ")
  runner.act(["wait 20", "hold escape 40"]) |> ignore
  assert_false(runner.game.cutscenes.is_playing())
  assert_eq(heard(), "left 10 20 500, cut 100 200 300")
  // The next scene has nothing to do with them.
  runner.game.cutscenes.play(
    scene()..cue(() => tone(600.0, 600.0, 900.0))..wait(60),
  )
  runner.act(["wait 5", "hold escape 40"]) |> ignore
  assert_eq(heard(), "left 10 20 500, cut 100 200 300 600")
  stop_listening()
}

///|
test "a scene seen to its end lets its sounds ring out, also when the next is skipped" {
  listen()
  let runner = acting(noisy())
  runner.act(["wait 100"]) |> ignore
  assert_false(runner.game.cutscenes.is_playing())
  assert_eq(heard(), "left 100 200 300 400 500, cut ")
  runner.game.cutscenes.play(scene()..wait(60))
  runner.act(["wait 5", "hold escape 40"]) |> ignore
  assert_eq(heard(), "left 100 200 300 400 500, cut ")
  stop_listening()
}

///|
test "a game that skips the scene itself stops the sounds too" {
  listen()
  let runner = acting(noisy())
  runner.act(["wait 5"]) |> ignore
  runner.game.cutscenes.director.skip()
  runner.act(["wait 1"]) |> ignore
  assert_eq(heard(), "left 500, cut 100")
  stop_listening()
}
