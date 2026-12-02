///|
extern "js" fn stress_particle_count() -> Int32 =
  #| () => {
  #|   const raw = new URLSearchParams(globalThis.location?.search).get('particles');
  #|   if (raw === null) return 0;
  #|   const n = Number(raw);
  #|   if (!Number.isInteger(n) || n < 1 || n > 65536) throw new RangeError("particles must be 1..65536");
  #|   return n;
  #| }
