///|
/// Saved seeds and recorded runs depend on these exact numbers.
test "a seed always gives the same numbers" {
  let rng = @random.Rng::new(1)
  let numbers = Array::makei(8, _ => rng.below(1000))
  @debug.assert_eq(numbers, [488, 961, 707, 671, 182, 327, 510, 239])
}

///|
test "every seed starts, neighbours differ" {
  // The seed whose product with the multiplier cancels the offset.
  let firsts : Array[Int32] = []
  for seed in -50..<50 {
    let first = @random.Rng::new(seed).below(1 << 24)
    assert_false(firsts.contains(first))
    firsts.push(first)
  }
}

///|
test "choosing from nothing uses up no number" {
  let (a, b) = (@random.Rng::new(5), @random.Rng::new(5))
  assert_eq(a.below(0), 0)
  assert_eq(a.below(-3), 0)
  assert_eq(a.range(4, 3), 4)
  assert_eq(a.below(100), b.below(100))
}

///|
test "ranges stay inside their ends and reach both" {
  let rng = @random.Rng::new(3)
  let seen = Array::make(7, 0)
  for _ in 0..<700 {
    seen[rng.range(-3, 3) + 3] += 1
    let x = rng.between(2.0, 2.5)
    assert_true(x >= 2.0 && x < 2.5)
    let unit = rng.unit()
    assert_true(unit >= 0.0 && unit < 1.0)
  }
  assert_true(seen.iter().all(count => count > 60 && count < 140))
}

///|
test "chances come out near their odds" {
  let rng = @random.Rng::new(9)
  let mut chance = 0
  let mut percent = 0
  let picked = Array::make(4, 0)
  for _ in 0..<4000 {
    if rng.chance(0.25) {
      chance += 1
    }
    if rng.percent(25) {
      percent += 1
    }
    picked[rng.weighted([1, 0, 2, 1])] += 1
  }
  assert_true((chance - 1000).abs() < 120)
  assert_true((percent - 1000).abs() < 120)
  assert_eq(picked[1], 0)
  assert_true((picked[2] - 2000).abs() < 160)
}

///|
test "never and always are exact, and cost one number each" {
  let (a, b) = (@random.Rng::new(11), @random.Rng::new(11))
  for _ in 0..<200 {
    assert_false(a.percent(0))
    assert_true(a.percent(100))
    b.below(2) |> ignore
    b.below(2) |> ignore
  }
  assert_eq(a.below(1000), b.below(1000))
}

///|
test "a shuffle keeps every item" {
  let rng = @random.Rng::new(2)
  let items = Array::makei(20, i => i)
  rng.shuffle(items)
  assert_false(items == Array::makei(20, i => i))
  items.sort()
  assert_true(items == Array::makei(20, i => i))
  assert_true(items.contains(rng.pick(items)))
}
