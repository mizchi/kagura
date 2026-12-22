///|
/// Zero-based ticks. The active interval is [contact, active_end).
pub struct Timing {
  contact : Int32
  active_end : Int32
  end : Int32
  cancel_from : Int32?
}

///|
#derive(Eq)
pub(all) enum Phase {
  Startup
  Active
  Recovery
  Done
}

///|
/// Clip the contact and active interval to the action. Omit cancel_from
/// to disallow interruption. A zero length action is already done.
pub fn Timing::new(
  contact~ : Int32,
  end~ : Int32,
  active~ : Int32 = 1,
  cancel_from? : Int32,
) -> Timing {
  let end = end.max(0)
  let contact = contact.clamp(min=0, max=end)
  let active_end = contact + active.clamp(min=0, max=end - contact)
  { contact, active_end, end, cancel_from, }
}

///|
pub fn Timing::phase(self : Timing, tick : Int32) -> Phase {
  if tick >= self.end {
    Done
  } else if tick < self.contact {
    Startup
  } else if tick < self.active_end {
    Active
  } else {
    Recovery
  }
}

///|
pub fn Timing::can_cancel(self : Timing, tick : Int32) -> Bool {
  self.cancel_from is Some(first) &&
  tick >= first &&
  tick >= 0 &&
  tick < self.end
}

///|
/// One pending command per channel. The caller decides eligibility and priority.
pub struct Buffer[T] {
  mut pending : T?
  priv mut remaining : Int32
}

///|
pub fn[T] Buffer::new() -> Buffer[T] {
  { pending: None, remaining: 0, }
}

///|
/// Replace the previous command. A non-positive lifetime clears the slot.
pub fn[T] Buffer::offer(self : Buffer[T], command : T, ticks~ : Int32) -> Unit {
  self.remaining = ticks.max(0)
  self.pending = if ticks > 0 { Some(command) } else { None }
}

///|
pub fn[T] Buffer::take(self : Buffer[T]) -> T? {
  let command = self.pending
  self.pending = None
  self.remaining = 0
  command
}

///|
/// Call once after each opportunity to consume input, skipping paused ticks.
pub fn[T] Buffer::advance(self : Buffer[T]) -> Unit {
  if self.remaining > 0 {
    self.remaining -= 1
    if self.remaining == 0 {
      self.pending = None
    }
  }
}
