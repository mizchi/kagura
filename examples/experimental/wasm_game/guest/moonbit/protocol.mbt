///|
/// Input state read from shared memory.
///
/// Mirrors the host's `InputSnapshot` layout field for field, including the
/// pointer and wheel axes this guest does not consume yet — the struct is the
/// record of the wire format, so dropping them would leave the next reader to
/// re-derive the byte offsets in `read_input` from scratch. That is why
/// `unused_field` (-7) is suppressed in `moon.pkg`.
priv struct InputState {
  cursor_x : Double
  cursor_y : Double
  wheel_x : Double
  wheel_y : Double
  keys : Array[Int32]
  mouse_btns : Array[Int32]
}

///|
/// Read InputSnapshot from linear memory at (ptr, len).
fn read_input(ptr : Int32) -> InputState {
  let cursor_x = mem_load_f64(ptr)
  let cursor_y = mem_load_f64(ptr + 8)
  let wheel_x = mem_load_f64(ptr + 16)
  let wheel_y = mem_load_f64(ptr + 24)
  let key_count = mem_load32(ptr + 32)
  let keys : Array[Int32] = []
  for i = 0; i < key_count; i = i + 1 {
    keys.push(mem_load32(ptr + 36 + i * 4))
  }
  let mouse_offset = ptr + 36 + key_count * 4
  let mouse_btn_count = mem_load32(mouse_offset)
  let mouse_btns : Array[Int32] = []
  for i = 0; i < mouse_btn_count; i = i + 1 {
    mouse_btns.push(mem_load32(mouse_offset + 4 + i * 4))
  }
  { cursor_x, cursor_y, wheel_x, wheel_y, keys, mouse_btns, }
}

///|
/// Check if a key code is currently pressed.
fn is_key_pressed(input : InputState, key_code : Int32) -> Bool {
  for k in input.keys {
    if k == key_code {
      return true
    }
  }
  false
}

///|
/// Check if any mouse button is pressed.
fn is_mouse_pressed(input : InputState) -> Bool {
  input.mouse_btns.length() > 0
}

///|
/// A single draw command to be sent to the host.
priv struct DrawCmd {
  vertex_count : Int32
  index_count : Int32
  src_image_id : Int32
  uniform_r : Int32
  uniform_g : Int32
  uniform_b : Int32
  uniform_a : Int32
  vertices : Array[Float]
  indices : Array[Int32]
}

///|
priv struct Utf8Slice {
  ptr : Int32
  len : Int32
}

///|
fn write_semantic_guest_config_bytes(
  logical_width : Int32,
  logical_height : Int32,
  target_tps : Int32,
  title : Utf8Slice,
) -> Int32 {
  let ptr = bump_alloc(16 + title.len)
  mem_store32(ptr, logical_width)
  mem_store32(ptr + 4, logical_height)
  mem_store32(ptr + 8, target_tps)
  mem_store32(ptr + 12, title.len)
  for i in 0..<title.len {
    mem_store8(ptr + 16 + i, mem_load8(title.ptr + i))
  }
  ptr
}

///|
/// Write semantic guest config to linear memory and return the pointer.
fn write_semantic_guest_config(
  logical_width : Int32,
  logical_height : Int32,
  target_tps : Int32,
  title : String,
) -> Int32 {
  let title_bytes = title.to_array()
  let title_ptr = bump_alloc(title_bytes.length())
  for i = 0; i < title_bytes.length(); i = i + 1 {
    mem_store8(title_ptr + i, title_bytes[i].to_int())
  }
  write_semantic_guest_config_bytes(logical_width, logical_height, target_tps, {
    ptr: title_ptr,
    len: title_bytes.length(),
  })
}

///|
/// Write an array of DrawCmds to linear memory and return the pointer.
fn write_draw_commands(cmds : Array[DrawCmd]) -> Int32 {
  let ptr = bump_alloc(4)
  mem_store32(ptr, cmds.length())
  for cmd in cmds {
    let header_size = wire_draw_header_bytes
    let verts_size = cmd.vertex_count * wire_vertex_components * 4 // V * 4 floats * 4 bytes
    let indices_size = cmd.index_count * 4
    let cmd_ptr = bump_alloc(header_size + verts_size + indices_size)
    mem_store32(cmd_ptr, cmd.vertex_count)
    mem_store32(cmd_ptr + 4, cmd.index_count)
    mem_store32(cmd_ptr + 8, cmd.src_image_id)
    mem_store32(cmd_ptr + 12, cmd.uniform_r)
    mem_store32(cmd_ptr + 16, cmd.uniform_g)
    mem_store32(cmd_ptr + 20, cmd.uniform_b)
    mem_store32(cmd_ptr + 24, cmd.uniform_a)
    for i = 0; i < cmd.vertices.length(); i = i + 1 {
      mem_store_f32(cmd_ptr + wire_draw_header_bytes + i * 4, cmd.vertices[i])
    }
    let idx_base = cmd_ptr + wire_draw_header_bytes + verts_size
    for i = 0; i < cmd.indices.length(); i = i + 1 {
      mem_store32(idx_base + i * 4, cmd.indices[i])
    }
  }
  ptr
}
