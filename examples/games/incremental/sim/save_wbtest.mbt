///|
/// A night in the middle: style chosen, ship out, second night.
fn middle() -> World {
  let world = World::new(5)
  world.floor = 4
  world.gather(5.0e5)
  world.stones = 1
  world.charts = 2
  assert_or_abort(world.dawn())
  world.gather(9.0e4)
  assert_or_abort(world.buy(Helper))
  assert_or_abort(world.buy(Balloon))
  world.choose_style(Hands)
  assert_or_abort(world.sail(Comet))
  for _ in 0..<700 {
    world.step()
  }
  world
}

///|
fn assert_or_abort(ok : Bool) -> Unit {
  guard! ok
}

///|
test "a night comes back as it was left" {
  let world = middle()
  let text = world.save()
  guard World::load(text, 9) is Some(back) else { fail("not read back") }
  assert_eq(back.save(), text)
  assert_eq(back.seeds, world.seeds)
  assert_eq(back.machine_rate(), world.machine_rate())
  // Machines get back to work at once.
  assert_eq(back.trips[0].length(), 1)
  back.step()
  assert_eq(back.ticks, world.ticks + 1)
}

///|
test "damaged saves are refused, never trusted" {
  let text = middle().save()
  for end in 0..<text.length() {
    assert_true(World::load(text[:end].to_owned(), 1) is None)
  }
  for
    bad in [
      "",
      "null",
      "[]",
      "{}",
      "星くず",
      text.replace(old="\"version\":1", new="\"version\":2"),
      text.replace(old="\"dust\":", new="\"dust\":-"),
      text.replace(old="\"best\":500000", new="\"best\":1e300"),
      text.replace(old="\"owned\":[1,1,", new="\"owned\":[1,99999,"),
      text.replace(old="\"owned\":[1,1,", new="\"owned\":["),
      text.replace(old="\"voyage\":[2,", new="\"voyage\":[7,"),
      text.replace(old="\"counts\":[4,", new="\"counts\":[7,"),
      text.replace(old="\"counts\":[4,", new="\"counts\":[\"4\","),
    ] {
    assert_true(bad != text)
    assert_true(World::load(bad, 1) is None)
  }
}
