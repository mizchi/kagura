///|
/// A fixed number of unique assignments. The caller chooses an empty value,
/// e.g. None for Layout[Action?]. Indices are zero-based.
pub(all) struct Layout[T] {
  size : Int32
  empty : T
  allow_empty : Bool
}

///|
fn[T : Eq] Layout::valid(self : Layout[T], slots : Array[T]) -> Bool {
  if slots.length() != self.size {
    return false
  }
  for i, item in slots {
    if item == self.empty {
      if !self.allow_empty {
        return false
      }
      continue
    }
    for previous in 0..<i {
      if slots[previous] == item {
        return false
      }
    }
  }
  true
}

///|
/// Validate a whole snapshot before accepting any entry. Empty slots do not
/// need authorization. The returned array is independent of the input.
pub fn[T : Eq] Layout::restore(
  self : Layout[T],
  saved : Array[T],
  available~ : (T) -> Bool = _ => true,
) -> Array[T]? {
  if !self.valid(saved) || saved.any(v => v != self.empty && !available(v)) {
    return None
  }
  Some(saved.copy())
}

///|
/// Assign a value, swapping with its previous slot if already present.
/// Availability is checked only for the requested value, so a stale assignment
/// elsewhere cannot prevent replacing or removing it. Never mutates slots.
pub fn[T : Eq] Layout::assign(
  self : Layout[T],
  slots : Array[T],
  index : Int32,
  value : T,
  available~ : (T) -> Bool = _ => true,
) -> Array[T]? {
  if index < 0 || index >= self.size || !self.valid(slots) {
    return None
  }
  if value == self.empty {
    if !self.allow_empty {
      return None
    }
  } else if !available(value) {
    return None
  }
  let result = slots.copy()
  if value != self.empty {
    for i, old in slots {
      if old == value {
        result[i] = slots[index]
        break
      }
    }
  }
  result[index] = value
  Some(result)
}
