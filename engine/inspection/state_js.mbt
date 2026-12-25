///|
extern "js" fn publish_state_js(state : () -> String) -> Unit =
  #| state => {
  #|   globalThis.kaguraGame = { ...globalThis.kaguraGame, snapshot: () => JSON.parse(state()) };
  #| }

///|
/// Let Studio and `kagura play` read the game's state. Call it before
/// `@engine.run`; `state` runs only when a tool asks, so it costs nothing while
/// playing. A game with editable fields uses `register_fields` instead.
pub fn publish_state(state : () -> Json) -> Unit {
  publish_state_js(() => state().stringify())
}
