///|
/// Storage for one test, which ignores writes to the key `locked`.
extern "js" fn open_store(locked : String) -> Unit =
  #| locked => {
  #|   globalThis.__playkitStore = new Proxy({}, {
  #|     set(target, key, value) { if (key !== locked) target[key] = value; return true; },
  #|   });
  #| }

///|
extern "js" fn close_store() -> Unit =
  #| () => { delete globalThis.__playkitStore; }

///|
/// Finish the night in hand, and what the storage has afterwards.
fn stored_after(game : Workshop) -> (String, String) {
  game.finish()
  (@kit.load(record_key), @kit.load(save_key))
}

///|
test "a night is given up only when its result is stored" {
  for locked in ["", record_key] {
    open_store(locked)
    let game = Workshop::open(stored(ticks=36000), "")
    game.keep()
    let night = @kit.load(save_key)
    let after = stored_after(game)
    close_store()
    assert_true(night != "")
    assert_eq(after, if locked == "" { ("36000", "") } else { ("", night) })
  }
}

///|
test "two windows keep the shorter night" {
  open_store("")
  let first = Workshop::open(stored(ticks=36000), "")
  let second = Workshop::open(stored(ticks=43200), "")
  let one = stored_after(first)
  let two = stored_after(second)
  close_store()
  assert_eq(one, ("36000", ""))
  assert_eq(two, ("36000", ""))
  assert_eq((second.record, second.last_record), (36000, 36000))
}
