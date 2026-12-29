;; Link the pure Lyren export directly. Only the host call suspends.
(module
  (import "kagura" "step_fixed_timestep"
    (func $step (param f64 i32 f64 i32 i32) (result i32 f64 f64 i32)))
  (import "host" "next_frame" (func $frame (param i32 i32 f64) (result f64)))
  (func (export "run") (result i32)
    (local $tick i32) (local $updates i32)
    (local $rest f64) (local $alpha f64) (local $elapsed f64)
    (loop $frames
      (local.set $elapsed (call $frame (local.get $tick) (local.get $updates) (local.get $alpha)))
      (if (f64.lt (local.get $elapsed) (f64.const 0)) (then (return (local.get $tick))))
      (call $step (local.get $rest) (local.get $tick) (local.get $elapsed) (i32.const 60) (i32.const 5))
      local.set $tick
      local.set $rest
      local.set $alpha
      local.set $updates
      br $frames)
    unreachable))
