///|
/// Only the JS build has tools to read it.
pub fn publish_state(state : () -> Json) -> Unit {
  ignore(state)
}
