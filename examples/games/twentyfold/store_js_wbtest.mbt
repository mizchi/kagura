///|
/// Storage for one test, which ignores writes to the key `locked`. Opened again,
/// it still has what was stored.
extern "js" fn open_store(locked : String) -> Unit =
  #| locked => {
  #|   globalThis.__playkitStore = new Proxy({...globalThis.__playkitStore}, {
  #|     set(target, key, value) { if (key !== locked) target[key] = value; return true; },
  #|   });
  #| }

///|
extern "js" fn close_store() -> Unit =
  #| () => { delete globalThis.__playkitStore; }

///|
test "a run is given up only when its result is stored" {
  for locked in ["", record_key] {
    open_store(locked)
    let game = at_the_last_door(-95.0)
    game.keep(current(game))
    let before = @kit.load(run_key)
    assert_true(before != "")
    @testing.press(game, "fight")
    see_out(game)
    assert_true(current(game).stage is Ended(true))
    @testing.press(game, "proceed")
    let stored = read_record(@kit.load(record_key)).cleared[0]
    let kept = @kit.load(run_key)
    close_store()
    if locked == "" {
      assert_eq((stored, kept), (1, ""))
    } else {
      assert_eq(stored, 0)
      assert_true(
        @sim.Run::restore(kept) is Some(run) && run.at == current(game).at,
      )
    }
  }
}

///|
test "two windows add to one record" {
  open_store("")
  let first = at_the_last_door(-95.0)
  let second = at_the_last_door(900.0)
  for game in [first, second] {
    @testing.press(game, "fight")
    see_out(game)
  }
  let third = at_the_last_door(-95.0)
  @testing.press(third, "fight")
  see_out(third)
  // Going on from the first result does not bring the older record back.
  @testing.press(first, "proceed")
  let record = read_record(@kit.load(record_key))
  close_store()
  assert_eq(record.cleared[0], 2)
  assert_eq(record.open, first.record.open)
  assert_eq(record.best[0], first.record.best[0])
  assert_eq(second.record.cleared[0], 1)
}

///|
test "a result that could not be stored is counted later" {
  open_store(record_key)
  let first = at_the_last_door(-95.0)
  let second = at_the_last_door(-95.0)
  @testing.press(first, "fight")
  see_out(first)
  // The storage takes records again, and the other window wins too.
  open_store("")
  @testing.press(second, "fight")
  see_out(second)
  @testing.press(first, "proceed")
  let record = read_record(@kit.load(record_key))
  close_store()
  assert_eq(record.cleared[0], 2)
  assert_eq(first.record.cleared[0], 2)
}

///|
test "ending a run leaves the one of another window" {
  open_store("")
  let first = at_the_last_door(-95.0)
  first.keep(current(first))
  let second = at_the_last_door(900.0)
  second.keep(current(second))
  let other = @kit.load(run_key)
  @testing.press(first, "fight")
  see_out(first)
  @testing.press(first, "proceed")
  let after_first = @kit.load(run_key)
  @testing.press(second, "fight")
  see_out(second)
  let after_second = @kit.load(run_key)
  close_store()
  assert_true(other != "")
  assert_eq(after_first, other)
  assert_eq(after_second, "")
}
