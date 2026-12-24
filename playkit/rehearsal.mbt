///|
/// Plays a game inside a test by the same lines that `kagura play` takes, and
/// keeps them. A bot that found a way to win can so be replayed in the browser,
/// step for step.
struct Rehearsal[G] {
  runner : Runner[G]
  limit : Int32
  lines : Array[String]
}

///|
/// A bot that gets nowhere fails after `limit` steps, ten minutes of play, rather
/// than running for ever.
pub fn[G] Rehearsal::new(
  game : G,
  width~ : Int32 = 960,
  height~ : Int32 = 540,
  limit~ : Int32 = 10 * 60 * 60,
) -> Rehearsal[G] {
  { runner: Runner::new(game, width, height), limit, lines: [], }
}

///|
/// Do one line, and fail when `kagura play` would. `shot` lines are only kept.
pub fn[G : Game] Rehearsal::play(
  self : Rehearsal[G],
  line : String,
) -> Unit raise {
  self.lines.push(line)
  guard !line.has_prefix("shot ") else { return }
  let mut problem = ""
  self.runner.obey(line, found => problem = found)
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
/// was made with, and `start` the moment it began at.
pub fn[G] Rehearsal::command(
  self : Rehearsal[G],
  seed~ : Int32,
  start~ : String = "",
) -> String {
  let lines = self.lines.map(line => "\"\{line}\"").join(" ")
  let start = if start == "" { "" } else { " --start \{start}" }
  "kagura play --seed \{seed}\{start} \{lines}"
}
