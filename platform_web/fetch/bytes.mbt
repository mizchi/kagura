///|
/// fetch → Bytes bridge for JS target.
/// Uses globalThis.__kagura_fetch[id] to support concurrent fetches.

///|
extern "js" fn js_fetch_url(
  url : String,
  fetch_id : Int32,
  on_done : (Int32, Int32) -> Unit,
) -> Unit =
  #| (url, id, onDone) => {
  #|   if (!globalThis.__kagura_fetch) globalThis.__kagura_fetch = {};
  #|   fetch(url)
  #|     .then(r => {
  #|       if (!r.ok) throw new Error(`HTTP ${r.status}`);
  #|       return r.arrayBuffer();
  #|     })
  #|     .then(buf => {
  #|       globalThis.__kagura_fetch[id] = new Uint8Array(buf);
  #|       onDone(id, globalThis.__kagura_fetch[id].length);
  #|     })
  #|     .catch(() => { onDone(id, -1); });
  #| }

///|
extern "js" fn js_fetch_buf_byte(fetch_id : Int32, index : Int32) -> Int32 =
  #| (id, i) => globalThis.__kagura_fetch[id][i]

///|
extern "js" fn js_fetch_buf_clear(fetch_id : Int32) -> Unit =
  #| (id) => { delete globalThis.__kagura_fetch[id]; }

///|
/// Answers at once when a tool runs the game without a page: one frame cannot
/// wait for a promise. `read_file` is the tool's rule for what a game may read;
/// without it the files are next to the bundle. False when there is no such tool,
/// or when `url` is not a file of the game.
extern "js" fn js_read_without_page(
  url : String,
  found : (Bytes) -> Unit,
  missing : () -> Unit,
) -> Bool =
  #| (url, found, missing) => {
  #|   const host = globalThis.__kaguraHeadless;
  #|   if (!(host?.read_file || host?.asset_root) || /^([a-z][a-z0-9+.-]*:|\/\/)/i.test(url)) return false;
  #|   let bytes = null;
  #|   if (host.read_file) bytes = host.read_file(url);
  #|   else {
  #|     const path = `${host.asset_root}/${url.replace(/[?#].*$/s, "")}`;
  #|     try { bytes = new Uint8Array(process.getBuiltinModule("node:fs").readFileSync(path)); } catch { /* missing */ }
  #|   }
  #|   if (bytes) found(bytes); else missing();
  #|   return true;
  #| }

///|
let fetch_id_counter : Ref[Int32] = Ref(0)

///|
/// The callback runs later in a page, and before this returns in `kagura play`
/// and `just render`.
pub fn fetch_bytes(url : String, callback : (Bytes?) -> Unit) -> Unit {
  if js_read_without_page(url, bytes => callback(Some(bytes)), () => {
      callback(None)
    }) {
    return
  }
  let id = fetch_id_counter.val
  fetch_id_counter.val = id + 1
  js_fetch_url(url, id, fn(fid, len) {
    if len < 0 {
      callback(None)
      return
    }
    let arr : Array[Byte] = Array::make(len, b'\x00')
    for i in 0..<len {
      arr[i] = js_fetch_buf_byte(fid, i).to_byte()
    }
    js_fetch_buf_clear(fid)
    callback(Some(Bytes::from_array(arr)))
  })
}
