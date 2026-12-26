///|
/// The sounds of a game that are files, or will be. The code names a sound and
/// says what to hear until there is a file for it. Which file that is stands in
/// a list, so that replacing one changes no code:
///
/// ```json
/// {"version": 1, "sounds": {
///   "gate": {"file": "./assets/sounds/gate.ogg", "volume": 0.6},
///   "lesson_1": {"file": "./assets/sounds/lesson_1.wav", "stand_in": true}
/// }}
/// ```
///
/// A file is WAV, Ogg or MP3. `stand_in` marks one that will be made again. The
/// lines of a scene name their voices in the same list.
struct Sounds {
  list : String
  stand_ins : Map[String, () -> Unit]
  files : Map[String, Recording]
  /// Names that `play` was asked for and nobody knows.
  unknown : Array[String]
  /// How many files are on their way.
  mut awaited : Int32
  /// The notes of the voice that speaks.
  mut voice : Array[Int32]
  /// When its recording is over, on the clock of the page.
  mut speaks_until : Double
}

///|
priv struct Recording {
  id : Int32
  ticks : Int32
  /// For how long it is heard: not at all where nobody listens.
  heard_ms : Double
  volume : Double
  stand_in : Bool
}

///|
let next_recording : Ref[Int32] = Ref(1)

///|
/// `stand_ins` has every sound the game plays by name, with what to hear until
/// its file is there: `{ "gate": () => @kit.tone(90.0, 60.0, 900.0) }`. `list` is
/// the file described above. Hand it to `run`, or call `load`.
pub fn Sounds::new(
  stand_ins : Map[String, () -> Unit],
  list~ : String = "assets/sounds/index.json",
) -> Sounds {
  {
    list,
    stand_ins,
    files: Map([]),
    unknown: [],
    awaited: 0,
    voice: [],
    speaks_until: 0.0,
  }
}

///|
/// Read the list and its files. What cannot be read keeps its stand-in, and the
/// console tells about it.
pub fn Sounds::load(self : Sounds) -> Unit {
  self.awaited += 1
  @fetch.fetch_bytes("./" + self.list, bytes => {
    let entries = try read_list(bytes.unwrap_or(b"")) catch {
      _ => {
        report_script_error("cannot read the list of sounds \{self.list}")
        Map([])
      }
    } noraise {
      entries => entries
    }
    for name, entry in entries {
      self.fetch(name, entry)
    }
    self.awaited -= 1
  })
}

///|
#derive(FromJson)
priv struct Entry {
  file : String
  volume : Double?
  stand_in : Bool?
}

///|
fn read_list(bytes : Bytes) -> Map[String, Entry] raise {
  match @json.parse(@utf8.decode(bytes)) {
    { "version": 1, "sounds": sounds, .. } => @json.from_json(sounds)
    _ => fail("not a list of sounds")
  }
}

///|
fn Sounds::fetch(self : Sounds, name : String, entry : Entry) -> Unit {
  let failed = (why : String) => {
    self.awaited -= 1
    report_script_error("cannot play the sound \{name}: \{entry.file} \{why}")
  }
  self.awaited += 1
  @fetch.fetch_bytes(entry.file, bytes => {
    guard bytes is Some(bytes) else {
      failed("cannot be read")
      return
    }
    guard @soundfile.seconds(bytes) is Some(seconds) else {
      failed("is no WAV, Ogg or MP3 file")
      return
    }
    let id = next_recording.val
    next_recording.val += 1
    host_record(id, bytes, heard => {
      if heard >= 0.0 {
        self.awaited -= 1
        self.files[name] = {
          id,
          ticks: (seconds * 60.0 - 0.001).ceil().to_int().max(1),
          heard_ms: heard * 1000.0,
          volume: entry.volume.unwrap_or(1.0),
          stand_in: entry.stand_in.unwrap_or(false),
        }
      } else {
        failed("is something this browser does not play")
      }
    })
  })
}

///|
/// Whether loading is over, well or badly.
pub fn Sounds::settled(self : Sounds) -> Bool {
  self.awaited == 0
}

///|
/// Play the file of this name, or its stand-in. Tools hear the name either way.
pub fn Sounds::play(self : Sounds, name : String) -> Unit {
  if !self.start(name) && !self.unknown.contains(name) {
    self.unknown.push(name)
    report_script_error("no sound is called \{name}")
  }
}

///|
fn Sounds::start(self : Sounds, name : String) -> Bool {
  if self.files.get(name) is Some(file) {
    name_sound(name)
    notes.val += 1
    host_recording(notes.val, file.id, file.volume)
    return true
  }
  guard self.stand_ins.get(name) is Some(stand_in) else { return false }
  name_sound(name)
  let before = unnamed.val
  unnamed.val = false
  stand_in()
  unnamed.val = before
  true
}

///|
/// Speak a line, for the `says` of a director: "" stops the voice. One without a
/// recording says nothing, unless it has a stand-in.
pub fn Sounds::say(self : Sounds, name : String) -> Unit {
  self.speaks_until = 0.0
  if name == "" {
    host_hush(FixedArray::from_array(self.voice))
    self.voice = []
    return
  }
  let since = notes.val
  self.start(name) |> ignore
  self.voice = Array::makei(notes.val - since, i => since + 1 + i)
  // A tool that plays the page does not wait for the sound.
  if self.files.get(name) is Some(file) && !waits_for_script() {
    self.speaks_until = @runtime.clock_now_ms() + file.heard_ms
  }
}

///|
/// Whether the recording that `say` began can still be heard, for the `speaks` of a
/// director. Never where nobody listens, as in `kagura play`.
pub fn Sounds::speaks(self : Sounds) -> Bool {
  @runtime.clock_now_ms() < self.speaks_until
}

///|
/// What is known of a recording, for the `voices` of a director. It is the same
/// when nobody can hear it, so a scene takes the same time.
pub fn Sounds::voice(self : Sounds, name : String) -> @cutscene.Voice? {
  self.files
  .get(name)
  .map(file => { ticks: file.ticks, stand_in: file.stand_in, })
}

///|
/// The sounds that wait for their finished file, as "sound name". The voices of
/// a scene are in `Cutscenes::stand_ins`.
pub fn Sounds::stand_ins(self : Sounds) -> Array[String] {
  self.stand_ins
  .keys()
  .filter(name => self.files.get(name).map_or(true, file => file.stand_in))
  .map(name => "sound \{name}")
  .to_array()
}
