///|
/// Print how each plan fares on every difficulty, then how much each hero, item
/// and relic is worth in even battles. Run it after changing any number:
/// `moon run trial --target native --release`, with `-- runs` or `-- duels` for
/// one half of it. `-- saves 7` prints saved runs instead, one of each kind of
/// stop on each floor, for `kagura play --store`.
fn main {
  let args = @env.args()
  if args.contains("saves") {
    saves(args)
    return
  }
  if !args.contains("duels") {
    runs()
  }
  if !args.contains("runs") {
    duels()
  }
}

///|
fn runs() -> Unit {
  let games = 60
  for difficulty in 0..<@sim.difficulty_names.length() {
    for plan in [Sensible, Careless, Idle] {
      if plan == Idle && difficulty > 0 {
        continue
      }
      let total = Array::make(9, 0)
      let beaten = Array::make(9, 0)
      let mut won = 0
      let mut progress = 0
      let mut seconds = 0
      let mut battles = 0
      let mut timeouts = 0
      let mut rank = 0
      for seed in 0..<games {
        let result = play(seed + 1, difficulty, plan)
        won += result.won.to_int()
        progress += result.progress
        seconds += result.seconds
        battles += result.battles
        timeouts += result.timeouts
        rank += result.rank
        for slot in 0..<9 {
          total[slot] += result.fought[slot]
          beaten[slot] += result.beaten[slot]
        }
      }
      let rates = total.mapi((slot, count) => {
        if count == 0 {
          "-"
        } else {
          "\{beaten[slot] * 100 / count}"
        }
      })
      println(
        "\{@sim.difficulty_names[difficulty]} \{debug_name(plan)}: won \{won * 100 / games}% progress \{progress * 10 / games} rank \{rank * 10 / games} battle \{seconds / battles.max(1)}s x\{battles / games} timeouts \{timeouts} | win% \{rates.join(" ")}",
      )
    }
  }
}

///|
fn debug_name(plan : Plan) -> String {
  match plan {
    Sensible => "sensible"
    Careless => "careless"
    Idle => "idle"
  }
}

///|
/// The stops of one good run: a name, a tab and the save.
fn saves(args : Array[String]) -> Unit {
  let digits = args[args.length() - 1]
  let seed = digits
    .iter()
    .filter(ch => ch is ('0'..<='9'))
    .fold(init=0, (value, ch) => value * 10 + (ch.to_int() - '0'))
  let last : Map[String, String] = Map([])
  let result = play(seed, 1, Sensible, watch=run => {
    let name = match run.stage {
      Embark(_) => "embark"
      Road => "map"
      Prepare(foes) => if foes.place == Boss { "boss" } else { "prepare" }
      Spoils(_) => "spoils"
      Camp => "camp"
      Happen(_) => "event"
      Told(_) => "told"
      Trade(_) => "merchant"
      Ended(_) => "over"
    }
    // The last of its kind on a floor is the liveliest.
    last["\{name}\{run.floor + 1}"] = run.save()
  })
  for name, save in last {
    println("\{name}\t\{save}")
  }
  println("won\t\{result.won}")
}
