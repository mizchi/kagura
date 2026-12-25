///|
#derive(Eq)
priv enum Screen {
  Title
  Play(Int32)
  Result
}

///|
fn sample_state() -> SceneState[Screen] {
  SceneState::new(sample_definition(), Title, screen => {
    match screen {
      Title => "title"
      Play(_) => "play"
      Result => "result"
    }
  })
}

///|
test "a scene state follows declared edges and keeps the game's own values" {
  let state = sample_state()
  assert_eq(state.id(), "title")
  state.show(Play(1))
  state.show(Play(2))
  assert_true(state.current() == Play(2))
  state.change(Result)
  assert_eq(state.id(), "result")
}

///|
test "an undeclared change raises and leaves the scene as it was" {
  let state = sample_state()
  let refused = try {
    state.change(Result)
    false
  } catch {
    _ => true
  }
  assert_true(refused)
  assert_true(state.current() == Title)
}

///|
test "staying in a scene needs no edge" {
  let state = sample_state()
  state.show(Title)
  assert_eq(state.id(), "title")
}

///|
test "restoring a scene needs no edge, and play goes on from there" {
  let state = sample_state()
  state.restore(Result)
  assert_eq(state.id(), "result")
}

///|
test "panic showing an undeclared scene" {
  sample_state().show(Result)
}
