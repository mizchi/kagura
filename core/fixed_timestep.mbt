///|
/// Fixed-step simulation contract.
/// Ebiten refs:
/// - internal/clock/clock.go
/// - internal/ui/context.go (updateFrameImpl / update count handling)
#derive(Debug)
pub struct FixedStepConfig {
  tps : Int32
  max_updates_per_frame : Int32
}

///|
pub impl Show for FixedStepConfig with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
/// Scheduler state carried between frames.
/// Ebiten refs:
/// - internal/ui/context.go (tick progression and frame accumulator semantics)
#derive(Debug)
pub struct FixedStepState {
  accumulator_ms : Double
  tick : Int32
}

///|
pub impl Show for FixedStepState with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
/// Planned updates for one rendered frame.
/// Ebiten refs:
/// - run.go (Update / Draw separation)
/// - internal/ui/context.go (skip / interpolation flow)
#derive(Debug)
pub struct StepResult {
  updates : Int32
  alpha : Double
  next_state : FixedStepState
}

///|
pub impl Show for StepResult with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
pub fn default_fixed_step_config() -> FixedStepConfig {
  { tps: 60, max_updates_per_frame: 5, }
}

///|
pub fn new_fixed_step_config(
  tps : Int32,
  max_updates_per_frame : Int32,
) -> FixedStepConfig {
  { tps, max_updates_per_frame, }
}

///|
pub fn initial_fixed_step_state() -> FixedStepState {
  { accumulator_ms: 0.0, tick: 0, }
}

///|
fn safe_tps(config : FixedStepConfig) -> Int32 {
  if config.tps <= 0 {
    60
  } else {
    config.tps
  }
}

///|
fn safe_max_updates(config : FixedStepConfig) -> Int32 {
  if config.max_updates_per_frame <= 0 {
    1
  } else {
    config.max_updates_per_frame
  }
}

///|
pub fn step_fixed_timestep(
  state : FixedStepState,
  elapsed_ms : Double,
  config : FixedStepConfig,
) -> StepResult {
  let tps = safe_tps(config)
  let max_updates = safe_max_updates(config)
  let tick_ms = 1000.0 / tps.to_double()

  let normalized_elapsed = if elapsed_ms < 0.0 { 0.0 } else { elapsed_ms }
  let mut accumulator = state.accumulator_ms + normalized_elapsed

  let mut updates = 0
  while accumulator >= tick_ms && updates < max_updates {
    accumulator = accumulator - tick_ms
    updates = updates + 1
  }

  // Spiral-of-death protection: drop remaining backlog once capped.
  if updates == max_updates && accumulator >= tick_ms {
    accumulator = 0.0
  }

  {
    updates,
    alpha: accumulator / tick_ms,
    next_state: { accumulator_ms: accumulator, tick: state.tick + updates, },
  }
}

///|
/// `step_fixed_timestep` for a loop that runs once for every frame of a display.
/// The speed is the same, but the updates fall evenly on the frames. No clock is
/// exact: a display as fast as the game would often get no update in one frame and
/// two in the next.
pub fn pace_updates(
  state : FixedStepState,
  elapsed_ms : Double,
  config : FixedStepConfig,
) -> StepResult {
  let tick_ms = 1000.0 / safe_tps(config).to_double()
  let most = safe_max_updates(config)
  let elapsed = elapsed_ms.max(0.0)
  let owed = state.accumulator_ms + elapsed
  // What a frame of this length usually gets. It stays with that until the time
  // that is left is clearly too much or too little.
  let usual = (elapsed / tick_ms).round()
  let left = owed - usual * tick_ms
  let due = if usual >= 1.0 && left >= -0.25 * tick_ms && left < 1.25 * tick_ms {
    usual
  } else {
    (owed / tick_ms + 0.125).floor().max(0.0)
  }
  let (updates, rest) = if due > most.to_double() {
    // What cannot be caught up with is dropped.
    (most, 0.0)
  } else {
    (due.to_int(), owed - due * tick_ms)
  }
  {
    updates,
    alpha: (rest / tick_ms).clamp(min=0.0, max=1.0),
    next_state: { accumulator_ms: rest, tick: state.tick + updates, },
  }
}

///|
pub extend FixedStepConfig with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend FixedStepConfig with Show::{to_string, output}

///|
pub extend FixedStepState with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend FixedStepState with Show::{to_string, output}

///|
pub extend StepResult with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend StepResult with Show::{to_string, output}
