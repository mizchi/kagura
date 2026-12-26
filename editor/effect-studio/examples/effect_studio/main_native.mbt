///|
fn main {
  let state = EffectStudioState::new()
  @engine.run(
    update=fn(input) { state.update(input) },
    draw=fn(ctx) { state.draw(ctx) },
    updates_per_second=60,
    width=screen_w,
    height=screen_h,
    title="Effect Studio",
  )
}
