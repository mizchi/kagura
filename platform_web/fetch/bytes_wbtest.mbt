///|
/// Test helpers: populate the global fetch buffer synchronously for unit testing.

///|
extern "js" fn js_test_set_fetch_buf(
  fetch_id : Int32,
  b0 : Int32,
  b1 : Int32,
  b2 : Int32,
  b3 : Int32,
) -> Unit =
  #| (id, b0, b1, b2, b3) => {
  #|   if (!globalThis.__kagura_fetch) globalThis.__kagura_fetch = {};
  #|   globalThis.__kagura_fetch[id] = new Uint8Array([b0, b1, b2, b3]);
  #| }

///|
extern "js" fn js_test_has_fetch_buf(fetch_id : Int32) -> Bool =
  #| (id) => {
  #|   return !!(globalThis.__kagura_fetch && globalThis.__kagura_fetch[id]);
  #| }

///|
test "js_fetch_buf_byte reads individual bytes" {
  js_test_set_fetch_buf(9000, 0xCA, 0xFE, 0xBA, 0xBE)
  assert_eq(js_fetch_buf_byte(9000, 0), 0xCA)
  assert_eq(js_fetch_buf_byte(9000, 1), 0xFE)
  assert_eq(js_fetch_buf_byte(9000, 2), 0xBA)
  assert_eq(js_fetch_buf_byte(9000, 3), 0xBE)
}

///|
test "js_fetch_buf_clear removes buffer" {
  js_test_set_fetch_buf(9001, 1, 2, 3, 4)
  assert_true(js_test_has_fetch_buf(9001))
  js_fetch_buf_clear(9001)
  assert_true(!js_test_has_fetch_buf(9001))
}

///|
test "fetch_id_counter increments on each call" {
  let before = fetch_id_counter.val
  fetch_bytes("data:application/octet-stream;base64,AQIDBA==", fn(_r) {  })
  assert_eq(fetch_id_counter.val, before + 1)
  fetch_bytes("data:application/octet-stream;base64,AQIDBA==", fn(_r) {  })
  assert_eq(fetch_id_counter.val, before + 2)
}

///|
test "fetch_bytes smoke test with data URL does not throw" {
  fetch_bytes("data:application/octet-stream;base64,AQIDBA==", fn(_result) {  })
}

///|
test "fetch_bytes smoke test with invalid URL does not throw" {
  fetch_bytes("http://0.0.0.0:1/__nonexistent__", fn(_result) {  })
}

///|
/// Replaces fetch with one that settles immediately, so that callbacks can be
/// checked inside a synchronous test. The body is always [1, 2, 3, 4].
extern "js" fn js_test_stub_fetch(status : Int32) -> Unit =
  #| (status) => {
  #|   const resolved = (value) => ({
  #|     then(f) {
  #|       try {
  #|         const next = f(value);
  #|         return typeof next?.then === 'function' ? next : resolved(next);
  #|       } catch (error) { return rejected(error); }
  #|     },
  #|     catch() { return this; },
  #|   });
  #|   const rejected = (error) => ({
  #|     then() { return this; },
  #|     catch(f) { return resolved(f(error)); },
  #|   });
  #|   globalThis.__kagura_test_real_fetch ??= globalThis.fetch;
  #|   globalThis.fetch = () => {
  #|     const body = new Uint8Array([1, 2, 3, 4]);
  #|     return resolved({
  #|       ok: status >= 200 && status < 300,
  #|       status,
  #|       arrayBuffer: () => resolved(body.buffer),
  #|     });
  #|   };
  #| }

///|
extern "js" fn js_test_restore_fetch() -> Unit =
  #| () => { globalThis.fetch = globalThis.__kagura_test_real_fetch; }

///|
/// Stands in for `kagura play`, which knows one file.
extern "js" fn js_test_set_tool(active : Bool) -> Unit =
  #| (active) => {
  #|   if (active) globalThis.__kaguraHeadless = {
  #|     read_file: path => path === "./a.bin" ? new Uint8Array([7]) : null,
  #|   };
  #|   else delete globalThis.__kaguraHeadless;
  #| }

///|
test "without a page, a file is there at once or not at all" {
  let results : Array[Bytes?] = []
  js_test_set_tool(true)
  fetch_bytes("./a.bin", result => results.push(result))
  fetch_bytes("./b.bin", result => results.push(result))
  // Not a file, so this one is fetched.
  fetch_bytes("data:application/octet-stream;base64,AQ==", result => {
    results.push(result)
  })
  js_test_set_tool(false)
  assert_eq(results, [Some(b"\x07"), None])
}

///|
test "HTTP error pages are failures, not file contents" {
  let body = b"\x01\x02\x03\x04"
  for expected in [(200, Some(body)), (404, None), (500, None)] {
    let (status, want) = expected
    let results : Array[Bytes?] = []
    js_test_stub_fetch(status)
    fetch_bytes("/asset.bin", fn(result) { results.push(result) })
    js_test_restore_fetch()
    assert_eq(results, [want])
  }
}
