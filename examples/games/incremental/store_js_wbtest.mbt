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
/// A night of so many ticks with only the lamp left to build.
fn last_floor(ticks : Int32) -> Workshop raise {
  let night = stored(
    floor=6,
    night=2,
    dust=6.0e8,
    owned="30,25,20,10,12,8,8",
    style=2,
    lens=1,
    ticks~,
  )
  let game = go_on(night)
  game.keep()
  game
}

///|
/// Light the lamp, and what the storage has afterwards.
fn stored_after(game : Workshop) -> (String, String) raise {
  game.press("floor")
  @testing.wait(game, 300)
  assert_true(game.screen.current() == Over)
  (@kit.load(record_key), @kit.load(save_key))
}

///|
test "a night is given up only when its result is stored" {
  open_store(record_key)
  let (record, _) = stored_after(last_floor(36000))
  // The storage takes records again, and the player comes back.
  open_store("")
  let game = Workshop::new()
  let floor = game.saved.map(world => world.floor)
  game.press("start")
  let after = stored_after(game)
  close_store()
  assert_eq(record, "")
  assert_eq(floor, Some(6))
  assert_eq(after, (game.record.to_string(), ""))
}

///|
test "two windows keep the shorter night, and each its own" {
  open_store("")
  let first = last_floor(36000)
  let second = last_floor(43200)
  let other = @kit.load(save_key)
  let one = stored_after(first)
  let two = stored_after(second)
  close_store()
  assert_true(other != "")
  assert_eq(one, (first.record.to_string(), other))
  assert_eq(two, (first.record.to_string(), ""))
  assert_eq((second.record, second.last_record), (first.record, first.record))
}
