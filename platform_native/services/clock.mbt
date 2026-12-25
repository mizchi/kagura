///|
extern "C" fn now_ms() -> Double = "kagura_runtime_now_ms"

///|
/// Install early: capture configuration is read before a window is created.
/// Saves are left out, since native tests of a game install this too and would
/// use the player's. The hooks that open a window install those.
pub fn install() -> Unit {
  @fetch.set_bytes_loader(fn(path, complete) { complete(read_file(path, None)) })
  @host.set_clock(now_ms)
  @host.set_file_access({ read: read_file, write: write_file, })
}
