///|
/// Every entry has a typed stage and a stable save ID. A substep advances
/// the checkpoint while keeping the preceding step's visible number.
pub(all) enum Entry[S] {
  Step(S, String)
  Substep(S, String)
}

///|
/// An immutable linear definition. Each player stores only the active stage.
/// The final checkpoint is resumable but has no visible step or successor.
pub struct Track[S] {
  priv entries : Array[(S, String, Int32)]
  total : Int32
}

///|
/// Reject empty tracks, leading substeps, empty IDs and collisions between
/// any two stage values or save IDs (including the completion checkpoint).
pub fn[S : Eq] Track::new(
  stages : Array[Entry[S]],
  complete~ : (S, String),
) -> Track[S]? {
  if stages.is_empty() || complete.1.is_empty() {
    return None
  }
  let entries : Array[(S, String, Int32)] = []
  let mut number = 0
  for entry in stages {
    let (stage, id) = match entry {
      Step(stage, id) => {
        number += 1
        (stage, id)
      }
      Substep(stage, id) => (stage, id)
    }
    if number == 0 ||
      id.is_empty() ||
      stage == complete.0 ||
      id == complete.1 ||
      entries.any(e => e.0 == stage || e.1 == id) {
      return None
    }
    entries.push((stage, id, number))
  }
  entries.push((complete.0, complete.1, 0))
  Some({ entries, total: number, })
}

///|
pub fn[S] Track::start(self : Track[S]) -> S {
  self.entries[0].0
}

///|
fn[S : Eq] Track::position(self : Track[S], stage : S) -> Int32? {
  for index, entry in self.entries {
    if entry.0 == stage {
      return Some(index)
    }
  }
  None
}

///|
/// The application decides when the current objective has been achieved.
/// Advancing the terminal checkpoint or an unknown stage yields None.
pub fn[S : Eq] Track::next(self : Track[S], current : S) -> S? {
  guard self.position(current) is Some(i) && i + 1 < self.entries.length() else {
    return None
  }
  Some(self.entries[i + 1].0)
}

///|
/// Inclusive milestone check for gating interactions, including substeps.
pub fn[S : Eq] Track::reached(
  self : Track[S],
  current : S,
  milestone : S,
) -> Bool {
  guard self.position(current) is Some(i) && self.position(milestone) is Some(j) else {
    return false
  }
  i >= j
}

///|
/// One-based display number, absent for completed or unrelated stages.
pub fn[S : Eq] Track::step_number(self : Track[S], current : S) -> Int32? {
  guard self.position(current) is Some(i) && self.entries[i].2 > 0 else {
    return None
  }
  Some(self.entries[i].2)
}

///|
pub fn[S : Eq] Track::checkpoint(self : Track[S], current : S) -> String? {
  self.position(current).map(i => self.entries[i].1)
}

///|
/// Resolve a stable identifier without triggering any transition or reward.
pub fn[S] Track::restore(self : Track[S], id : String) -> S? {
  for entry in self.entries {
    if entry.1 == id {
      return Some(entry.0)
    }
  }
  None
}
