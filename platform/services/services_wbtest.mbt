///|
test "host services can be replaced without initializing a surface" {
  let files : Map[String, Bytes] = Map([])
  let environment : Ref[String?] = Ref(None)
  set_file_access({
    read: fn(path, override_env) {
      environment.val = override_env
      files.get(path)
    },
    write: fn(path, bytes) {
      files[path] = bytes
      true
    },
  })
  assert_true(write_file("capture", b"frame"))
  assert_eq(
    read_file("capture", override_env=Some("TEST_CONFIG")),
    Some(b"frame"),
  )
  assert_eq(environment.val, Some("TEST_CONFIG"))
  set_clock(fn() { 12.5 })
  assert_eq(now_ms(), 12.5)
  reset_file_access()
  reset_clock()
}

///|
test "frame scheduling passes callbacks to the installed host" {
  let scheduled : Array[() -> Unit] = []
  let exits : Array[() -> Unit] = []
  let phases : Array[(Double, Double, Double)] = []
  set_frame_host({
    request_frame: fn(callback) {
      scheduled.push(callback)
      fn() { () }
    },
    on_exit: fn(callback) {
      exits.push(callback)
      fn() { () }
    },
    publish_phases: fn(a, b, c) { phases.push((a, b, c)) },
  })
  let count = Ref(0)
  let _ = request_frame(fn() { count.val += 1 })
  let _ = on_exit(fn() { count.val += 10 })
  assert_eq(count.val, 0)
  scheduled[0]()
  exits[0]()
  publish_frame_phases(1, 2, 3)
  assert_eq(count.val, 11)
  assert_eq(phases, [(1, 2, 3)])
  reset_frame_host()
}

///|
test "render settings have defaults and can be replaced" {
  assert_eq(render_target_format(9001), Rgba8Unorm)
  assert_false(is_render_target_msaa(9001))
  assert_false(is_image_smooth(9001))
  assert_eq(shader_raster_state(9001), None)
  set_render_target_format(9001, Rgba16Float)
  set_render_target_msaa(9001, true)
  set_image_smoothing(9001, true)
  set_shader_raster_state(9001, cull=CullNone, depth_write=false)
  assert_eq(render_target_format(9001), Rgba16Float)
  assert_true(is_render_target_msaa(9001))
  assert_true(is_image_smooth(9001))
  set_shader_raster_state(9001, depth_compare=Always)
  assert_eq(
    shader_raster_state(9001),
    Some({ cull: None, depth_compare: Some(Always), depth_write: None, }),
  )
}

///|
test "without a host nothing is saved" {
  reset_save_access()
  assert_false(store_save("game.run", "floor 3"))
  assert_false(update_save("game.run", _ => "floor 3"))
  assert_eq(load_save("game.run"), "")
  let saves : Map[String, String] = Map([])
  set_save_access({
    load: key => saves.get_or_default(key, ""),
    store: (key, text) => {
      saves[key] = text
      true
    },
    update: (key, change) => {
      saves[key] = change(saves.get_or_default(key, ""))
      true
    },
  })
  assert_true(store_save("game.run", "floor 3"))
  assert_eq(load_save("game.run"), "floor 3")
  assert_true(update_save("game.run", text => "\{text}, room 2"))
  assert_eq(load_save("game.run"), "floor 3, room 2")
  assert_eq(load_save("game.record"), "")
  reset_save_access()
}
