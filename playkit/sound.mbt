///|
/// Short synthesized cues shared by the games. M mutes them.
#derive(Eq, Debug)
pub(all) enum Sound {
  /// A choice was accepted.
  Tick
  /// Something was placed or built.
  Place
  /// Money or points came in.
  Coin
  Shoot
  Hit
  /// The player was hurt or lost something.
  Hurt
  /// The input was refused.
  Deny
  /// A wave, day or fight begins.
  Start
  LevelUp
  Win
  Lose
}

///|
/// The number of the latest note. Every note has its own, also one that nobody
/// can hear.
let notes : Ref[Int32] = Ref(0)

///|
fn sound_note(
  wave : String,
  from : Double,
  to : Double,
  delay : Double,
  length : Double,
  gain : Double,
) -> Unit {
  notes.val += 1
  host_tone(notes.val, wave, from, to, delay, length, gain)
}

///|
/// The notes of the scene that plays, for stopping them when it is skipped. The
/// game's own do not belong to it, so they count only from `listen` to `rest`,
/// while the scene takes a step.
priv struct SceneSounds {
  notes : Array[Int32]
  /// The latest note that is not the scene's, while it takes a step.
  mut since : Int32?
}

///|
fn SceneSounds::listen(self : SceneSounds) -> Unit {
  self.since = Some(notes.val)
}

///|
fn SceneSounds::rest(self : SceneSounds) -> Unit {
  self.gather()
  self.since = None
}

///|
fn SceneSounds::gather(self : SceneSounds) -> Unit {
  guard self.since is Some(since) else { return }
  for id in since..<notes.val {
    self.notes.push(id + 1)
  }
  self.listen()
}

///|
/// Another scene begins. What was sounded before rings out.
fn SceneSounds::begin(self : SceneSounds) -> Unit {
  self.gather()
  self.notes.clear()
}

///|
/// The scene is skipped. What its facts sound from here on is not a part of it.
fn SceneSounds::stop(self : SceneSounds) -> Unit {
  self.gather()
  host_hush(FixedArray::from_array(self.notes))
  self.notes.clear()
}

///|
/// False while a named sound plays its stand-in: tools hear only the name, which
/// stays when a file takes its place.
let unnamed : Ref[Bool] = Ref(true)

///|
fn name_sound(name : String) -> Unit {
  if unnamed.val {
    host_heard(name)
  }
}

///|
/// Play a cue. `pitch` scales its frequency, for telling similar events apart.
pub fn play(sound : Sound, pitch~ : Double = 1.0) -> Unit {
  name_sound(@debug.to_string(sound))
  fn note(
    wave : String,
    from : Double,
    to : Double,
    delay : Double,
    length : Double,
    gain : Double,
  ) {
    sound_note(wave, from * pitch, to * pitch, delay, length, gain)
  }

  match sound {
    Tick => note("square", 660.0, 700.0, 0.0, 45.0, 0.03)
    Place => {
      note("triangle", 220.0, 150.0, 0.0, 90.0, 0.12)
      note("square", 440.0, 460.0, 40.0, 60.0, 0.03)
    }
    Coin => {
      note("square", 988.0, 988.0, 0.0, 60.0, 0.03)
      note("square", 1319.0, 1319.0, 60.0, 130.0, 0.03)
    }
    Shoot => note("square", 720.0, 240.0, 0.0, 70.0, 0.025)
    Hit => note("sawtooth", 240.0, 90.0, 0.0, 90.0, 0.06)
    Hurt => {
      note("sawtooth", 180.0, 60.0, 0.0, 220.0, 0.1)
      note("square", 95.0, 50.0, 0.0, 220.0, 0.06)
    }
    Deny => note("square", 150.0, 130.0, 0.0, 110.0, 0.05)
    Start =>
      for i, tone in [392.0, 523.0, 659.0] {
        note("triangle", tone, tone, i.to_double() * 90.0, 130.0, 0.09)
      }
    LevelUp =>
      for i, tone in [523.0, 659.0, 784.0, 1047.0] {
        note("square", tone, tone, i.to_double() * 65.0, 110.0, 0.035)
      }
    Win =>
      for i, tone in [523.0, 659.0, 784.0, 1047.0, 784.0, 1047.0] {
        note("square", tone, tone, i.to_double() * 110.0, 180.0, 0.04)
      }
    Lose =>
      for i, tone in [392.0, 330.0, 262.0, 196.0] {
        note("triangle", tone, tone * 0.96, i.to_double() * 160.0, 240.0, 0.1)
      }
  }
}

///|
/// A sound of your own: slides `from` one frequency `to` another in Hz over
/// `length` milliseconds. Call it several times with a `delay` for a melody or a
/// thicker sound. `wave` is "sine", "triangle", "square" or "sawtooth"; the last
/// two are loud, so give them a third of the volume.
pub fn tone(
  from : Double,
  to : Double,
  length : Double,
  wave~ : String = "triangle",
  delay~ : Double = 0.0,
  volume~ : Double = 0.1,
) -> Unit {
  name_sound("tone")
  sound_note(wave, from, to, delay, length, volume)
}
