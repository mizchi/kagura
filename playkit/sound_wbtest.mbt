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
  #|         start() {}, stop: at => { made.end = at; made.soon = at < this.currentTime + 0.1; },
  #|       });
  #|       heard.push(made);
  #|       return made;
  #|     }
  #|     createBufferSource() {
  #|       const made = node({ start: () => { made.from = made.buffer; made.end = this.currentTime + 1; }, stop: at => { made.end = at; made.soon = at < this.currentTime + 0.1; } });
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
  #|     .filter(note => (note.next.next.target === 0 && note.soon === true) === cut)
  #|     .map(note => note.from).join(" ");
  #|   return `left ${names(false)}, cut ${names(true)}`;
  #| }

///|
/// Let time pass on the device, which tells of the notes that end meanwhile.
extern "js" fn pass(seconds : Double) -> Unit =
  #| seconds => {
  #|   const now = (globalThis.__playkitAudio.currentTime += seconds);
  #|   for (const note of globalThis.__playkitTestHeard) {
  #|     if (note.end <= now && !note.over) { note.over = true; note.onended(); }
  #|   }
  #| }

///|
/// How many notes the page still knows.
extern "js" fn remembered() -> Int32 =
  #| () => globalThis.__playkitNotes.size

///|
extern "js" fn stop_listening() -> Unit =
  #| () => {
  #|   for (const name of ["AudioContext", "__playkitTestHeard", "__playkitAudio", "__playkitNotes", "__playkitMuted", "__playkitWaits"]) delete globalThis[name];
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

///|
test "what a fact sounds at a skip goes on when the next scene is skipped too" {
  listen()
  let runner = acting(scene()..wait(200)..fact(() => tone(1.0, 1.0, 9000.0)))
  runner.game.cutscenes.play(
    scene()..cue(() => tone(2.0, 2.0, 9000.0))..wait(200),
  )
  runner.act(["wait 5", "hold escape 40", "wait 5", "hold escape 40"]) |> ignore
  assert_eq(heard(), "left 1, cut 2")
}

///|
test "a skip does not stop the sounds of the scene before, which was seen to its end" {
  listen()
  let runner = acting(scene()..cue(() => tone(1.0, 1.0, 9000.0))..wait(10))
  runner.game.cutscenes.play(
    scene()..cue(() => tone(2.0, 2.0, 9000.0))..wait(200),
  )
  runner.act(["wait 20", "hold escape 40"]) |> ignore
  assert_eq(heard(), "left 1, cut 2")
}

///|
test "a cue that sounds and then skips the scene is stopped, its facts are not" {
  listen()
  let runner = acting(scene())
  runner.act(["wait 2"]) |> ignore
  let cutscenes = runner.game.cutscenes
  cutscenes.play(
    scene()
    ..wait(5)
    ..cue(() => {
      tone(1.0, 1.0, 9000.0)
      cutscenes.director.skip()
    })
    ..fact(() => tone(2.0, 2.0, 9000.0)),
  )
  runner.act(["wait 20"]) |> ignore
  assert_eq(heard(), "left 2, cut 1")
}

///|
test "the page forgets the notes that have ended, also those cut off" {
  listen()
  let runner = acting(scene()..cue(() => tone(1.0, 1.0, 9000.0))..wait(200))
  runner.act(["wait 2"]) |> ignore
  tone(2.0, 2.0, 1000.0)
  tone(3.0, 3.0, 5000.0)
  assert_eq(remembered(), 3)
  pass(1.5)
  assert_eq(remembered(), 2)
  runner.act(["wait 2", "hold escape 40"]) |> ignore
  pass(0.1)
  assert_eq(remembered(), 1)
  pass(4.0)
  assert_eq(remembered(), 0)
  stop_listening()
}
