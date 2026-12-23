///|
extern "js" fn register_js(
  paused : () -> Bool,
  pending : () -> Int32,
  updates : () -> Int32,
  pause : (Bool) -> Unit,
  step : (Int32) -> Bool,
) -> () -> Unit =
  #| (paused, pending, updates, pause, step) => {
  #|   const api = {
  #|     apiVersion: 1,
  #|     state: () => ({ paused: paused(), pendingSteps: pending(), updates: updates() }),
  #|     pause: value => {
  #|       if (typeof value !== "boolean") throw Error("Expected pause boolean");
  #|       pause(value);
  #|     },
  #|     step: (count = 1) => {
  #|       if (!Number.isInteger(count) || count < 1 || count > 600) throw Error("Expected 1-600 steps");
  #|       if (!step(count)) throw Error("Pause before stepping");
  #|     },
  #|   };
  #|   globalThis.kaguraDevtools = api;
  #|   return () => { if (globalThis.kaguraDevtools === api) delete globalThis.kaguraDevtools; };
  #| }

///|
/// Publish `globalThis.kaguraDevtools`. Returns the matching removal.
pub fn RunControl::register(self : RunControl) -> () -> Unit {
  register_js(
    () => self.paused,
    () => self.pending_steps,
    () => self.updates,
    value => self.pause(value),
    count => self.step(count),
  )
}
