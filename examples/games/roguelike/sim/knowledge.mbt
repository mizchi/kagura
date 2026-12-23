///|
/// What has been seen of one kind of enemy, over every attempt.
pub(all) struct Record {
  /// Attempts in which it was met.
  mut met : Int32
  mut killed : Int32
  /// Largest single wound it gave.
  mut worst : Int32
  /// Attempts it ended.
  mut deaths : Int32
  /// Its way of fighting has been seen, not only its shape.
  mut trait_seen : Bool
}

///|
/// Facts the player has observed. They outlive a character; which bottle holds
/// what does not, because that changes every time.
pub struct Knowledge {
  mut attempts : Int32
  mut wins : Int32
  mut deepest : Int32
  records : Map[MonsterKind, Record]
  /// How often each effect came out of an unknown bottle or scroll.
  outcomes : Map[Effect, Int32]
}

///|
pub fn Knowledge::new() -> Knowledge {
  { attempts: 0, wins: 0, deepest: 0, records: Map([]), outcomes: Map([]), }
}

///|
pub fn Knowledge::record(self : Knowledge, kind : MonsterKind) -> Record {
  match self.records.get(kind) {
    Some(record) => record
    None => {
      let record = {
        met: 0,
        killed: 0,
        worst: 0,
        deaths: 0,
        trait_seen: false,
      }
      self.records[kind] = record
      record
    }
  }
}

///|
pub fn Knowledge::seen(self : Knowledge, effect : Effect) -> Int32 {
  self.outcomes.get(effect).unwrap_or(0)
}

///|
/// Facts written down so far, for a progress count.
pub fn Knowledge::facts(self : Knowledge) -> Int32 {
  let mut count = self.outcomes.length()
  for _, record in self.records {
    if record.met > 0 {
      count += 1
    }
    if record.trait_seen {
      count += 1
    }
  }
  count
}

///|
pub fn Knowledge::to_text(self : Knowledge) -> String {
  let records : Array[Json] = monster_kinds.map(kind => {
    let record = self.record(kind)
    let row : Json = [
      record.met,
      record.killed,
      record.worst,
      record.deaths,
      if record.trait_seen {
        1
      } else {
        0
      },
    ]
    row
  })
  let outcomes : Array[Json] = effects.map(effect => {
    ToJson::to_json(self.seen(effect))
  })
  let value : Json = {
    "attempts": self.attempts,
    "wins": self.wins,
    "deepest": self.deepest,
    "monsters": Json::array(records),
    "effects": Json::array(outcomes),
  }
  value.stringify()
}

///|
fn whole(value : Json?) -> Int32 {
  match value {
    Some(Number(n, ..)) => n.to_int().max(0)
    _ => 0
  }
}

///|
/// Read saved facts. Anything unreadable is treated as not known yet: a broken
/// save must not keep the player from starting.
pub fn Knowledge::from_text(text : String) -> Knowledge {
  let known = Knowledge::new()
  let value = @json.parse(text) catch { _ => return known }
  guard value is Object(fields) else { return known }
  known.attempts = whole(fields.get("attempts"))
  known.wins = whole(fields.get("wins"))
  known.deepest = whole(fields.get("deepest"))
  if fields.get("monsters") is Some(Array(rows)) {
    for i, kind in monster_kinds {
      if rows.get(i) is Some(Array(row)) {
        let record = known.record(kind)
        record.met = whole(row.get(0))
        record.killed = whole(row.get(1))
        record.worst = whole(row.get(2))
        record.deaths = whole(row.get(3))
        record.trait_seen = whole(row.get(4)) > 0
      }
    }
  }
  if fields.get("effects") is Some(Array(counts)) {
    for i, effect in effects {
      let count = whole(counts.get(i))
      if count > 0 {
        known.outcomes[effect] = count
      }
    }
  }
  known
}
