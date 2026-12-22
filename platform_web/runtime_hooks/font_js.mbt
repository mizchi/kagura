///|
extern "js" fn js_load_font_data(name : String) -> Int32 =
  #| (name) => {
  #|   const root = globalThis;
  #|   const state = root.__kaguraWebRuntime;
  #|   if (!state || !state.fonts || !state.fonts[name]) return -1;
  #|   const data = state.fonts[name];
  #|   if (!(data instanceof Uint8Array)) return -1;
  #|   state._fontLoadBuffer = data;
  #|   return data.length;
  #| }

///|
extern "js" fn js_load_font_data_byte(offset : Int32) -> Int32 =
  #| (offset) => {
  #|   const root = globalThis;
  #|   const state = root.__kaguraWebRuntime;
  #|   if (!state || !state._fontLoadBuffer) return 0;
  #|   if (offset < 0 || offset >= state._fontLoadBuffer.length) return 0;
  #|   return state._fontLoadBuffer[offset];
  #| }

///|
fn bridge_load_font_data(name : String) -> Array[Int32]? {
  let size = js_load_font_data(name)
  if size <= 0 {
    return None
  }
  let data : Array[Int32] = Array::make(size, 0)
  for i in 0..<size {
    data[i] = js_load_font_data_byte(i)
  }
  Some(data)
}
