///|
/// Plays a game inside a test by the same lines that `kagura play` takes, and
/// keeps them. A bot that found a way to win can so be replayed with pictures or
/// in the browser, step for step.
struct Rehearsal[G] {
  runner : Runner[G]
  limit : Int32
  lines : Array[String]
}

///|
/// The game takes one step without input first, as it does when `kagura play`
/// starts it. A bot that gets nowhere fails after `limit` steps, ten minutes of play, rather
/// than running for ever.
pub fn[G : Game] Rehearsal::new(
  game : G,
  width~ : Int32 = 960,
  height~ : Int32 = 540,
  limit~ : Int32 = 10 * 60 * 60,
) -> Rehearsal[G] {
  let runner = Runner::new(game, width, height)
  runner.step()
  { runner, limit, lines: [], }
}

///|
/// Do one line, and fail when it cannot be played or presses what a player could
/// not. A `shot` is only checked and kept.
pub fn[G : Game] Rehearsal::play(
  self : Rehearsal[G],
  line : String,
) -> Unit raise {
  self.lines.push(line)
  let problem = self.runner.obey(line)
  if problem != "" {
    fail("\{line}: \{problem}")
  }
  if self.runner.tick > self.limit {
    let shown = self.runner.current().texts().join(" | ")
    let last = self.lines[(self.lines.length() - 5).max(0):].join(", ")
    fail(
      "not over after \{self.limit} steps. Last lines: \{last}. The screen shows: \{shown}",
    )
  }
}

///|
/// The command that plays the same from the start. `seed` is the one the game
/// was made with, and `start` the `--initial-state` it began at.
pub fn[G] Rehearsal::command(
  self : Rehearsal[G],
  seed~ : Int32,
  start~ : String = "",
) -> String {
  let lines = self.lines.map(shell_word).join(" ")
  let start = if start == "" { "" } else { " --initial-state \{start}" }
  "kagura play --seed \{seed}\{start} \{lines}"
}

///|
/// One argument for a POSIX shell. Double quotes read better, and do for most.
fn shell_word(text : String) -> String {
  if text.iter().any(ch => ch is ('"' | '$' | '`' | '\\' | '!')) {
    "'" + text.replace_all(old="'", new="'\\''") + "'"
  } else {
    "\"\{text}\""
  }
}
