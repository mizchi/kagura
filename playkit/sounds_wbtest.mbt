///|
/// Silence of this length: 8 bits, one channel, 1000 a second.
fn recording(ms : Int32) -> Bytes {
  let bytes = [
    ..b"RIFF\x00\x00\x00\x00WAVEfmt \x10\x00\x00\x00\x01\x00\x01\x00\xe8\x03\x00\x00\xe8\x03\x00\x00\x01\x00\x08\x00data",
    (ms & 255).to_byte(),
    (ms >> 8).to_byte(),
    b'\x00',
    b'\x00',
    ..Bytes::make(ms, b'\x80'),
  ]
  Bytes::from_array(bytes)
}

///|
/// Load `sounds` from these files.
fn Sounds::from_files(self : Sounds, files : Map[String, Bytes]) -> Unit {
  @fetch.set_bytes_loader((path, done) => done(files.get(path)))
  self.load()
  @fetch.reset_bytes_loader()
}

///|
fn listed(sounds : String) -> (String, Bytes) {
  (
    "./assets/sounds/index.json",
    @utf8.encode("{\"version\": 1, \"sounds\": {\{sounds}}}"),
  )
}

///|
test "a sound waits for its file, and one that will be made again still does" {
  let sounds = Sounds::new({
    "gate": () => (),
    "bell": () => (),
    "rain": () => (),
  })
  assert_eq(sounds.stand_ins(), ["sound gate", "sound bell", "sound rain"])
  sounds.from_files(
    Map([
      listed(
        (
          #|"gate": {"file": "gate.wav"},
          #|"bell": {"file": "bell.wav", "stand_in": true},
          #|"coach_1": {"file": "coach.wav", "volume": 0.5}
        ),
      ),
      ("gate.wav", recording(1000)),
      ("bell.wav", recording(500)),
      ("coach.wav", recording(1501)),
    ]),
  )
  assert_true(sounds.settled())
  assert_eq(sounds.stand_ins(), ["sound bell", "sound rain"])
  let known = (name : String) => {
    sounds.voice(name).map(voice => (voice.ticks, voice.stand_in))
  }
  debug_inspect(
    ["gate", "bell", "coach_1", "rain"].map(known),
    content="[Some((60, false)), Some((30, true)), Some((91, false)), None]",
  )
}

///|
test "what cannot be read keeps its stand-in" {
  let mut played = 0
  let sounds = Sounds::new({
    "gate": () => played += 1,
    "bell": () => played += 10,
  })
  sounds.from_files(
    Map([
      listed(
        (
          #|"gate": {"file": "gone.wav"}, "bell": {"file": "page.html"}
        ),
      ),
      ("page.html", b"<!doctype html>"),
    ]),
  )
  assert_true(sounds.settled())
  sounds.play("gate")
  sounds.play("bell")
  assert_eq(played, 11)
  assert_eq(sounds.stand_ins(), ["sound gate", "sound bell"])
  for list in [b"", b"{}", b"{\"version\": 1, \"sounds\": {\"gate\": {}}}"] {
    let sounds = Sounds::new({ "gate": () => played += 100 })
    sounds.from_files(Map([("./assets/sounds/index.json", list)]))
    assert_true(sounds.settled())
    sounds.play("gate")
  }
  assert_eq(played, 311)
}

///|
test "a scene waits for the voices of its lines, and tells which are missing" {
  let sounds = Sounds::new(Map([]))
  sounds.from_files(
    Map([
      listed(
        "\"a\": {\"file\": \"a.wav\"}, \"b\": {\"file\": \"b.wav\", \"stand_in\": true}",
      ),
      ("a.wav", recording(2000)),
      ("b.wav", recording(500)),
    ]),
  )
  let cutscenes : Cutscenes[Unit] = Cutscenes::new(sounds~)
  let scene = scene()
    ..line("一", ticks=20, voice="a")
    ..line("二", ticks=20, voice="b", draft=true)
    ..line("三", ticks=20, voice="c")
  assert_eq(cutscenes.stand_ins(scene), ["scene: 二", "voice b", "voice c"])
  cutscenes.play(scene)
  let mut ticks = 0
  while cutscenes.is_playing() {
    cutscenes.director.step()
    ticks += 1
  }
  assert_eq(ticks, 1 + 120 + 30 + 20)
}
