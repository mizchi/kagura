///|
fn should_prevent_canvas_scroll_key(key : Int32) -> Bool {
  key == 32 ||
  key == 33 ||
  key == 34 ||
  key == 35 ||
  key == 36 ||
  key == 37 ||
  key == 38 ||
  key == 39 ||
  key == 40
}

///|
extern "js" fn js_input_cursor_x() -> Double =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   return Number(state.cursorX ?? 0) || 0;
  #| }

///|
extern "js" fn js_input_cursor_y() -> Double =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   return Number(state.cursorY ?? 0) || 0;
  #| }

///|
extern "js" fn js_input_wheel_x() -> Double =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   return Number(state.wheelX ?? 0) || 0;
  #| }

///|
extern "js" fn js_input_wheel_y() -> Double =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return 0;
  #|   return Number(state.wheelY ?? 0) || 0;
  #| }

///|
extern "js" fn js_clear_input_wheel() -> Unit =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null) return;
  #|   state.wheelX = 0;
  #|   state.wheelY = 0;
  #| }

///|
/// Take what the page noted since the last call: `keyPresses` or `mousePresses`.
extern "js" fn js_take_presses(list : String) -> FixedArray[Int32] =
  #| (list) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   const presses = state?.[list];
  #|   if (!Array.isArray(presses)) return [];
  #|   state[list] = [];
  #|   return presses;
  #| }

///|
/// The same for touches: the id and the place of each, one after another.
extern "js" fn js_take_touch_starts() -> FixedArray[Double] =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (!Array.isArray(state?.touchStarts)) return [];
  #|   const starts = state.touchStarts;
  #|   state.touchStarts = [];
  #|   return starts.flatMap((touch) => [touch.id, touch.x, touch.y]);
  #| }

///|
let key_latch : @inputstate.PressLatch = @inputstate.PressLatch::new()

///|
let mouse_latch : @inputstate.PressLatch = @inputstate.PressLatch::new()

///|
let touch_latch : @inputstate.PressLatch = @inputstate.PressLatch::new()

///|
/// Where the touches began that the game has yet to see.
let touch_starts : Ref[Array[@core.TouchPoint]] = Ref([])

///|
/// The touches of this update, with those that are over already.
fn latch_touches(down : Array[@core.TouchPoint]) -> Array[@core.TouchPoint] {
  let pressed : Array[Int32] = []
  let starts = js_take_touch_starts()
  for i = 0; i + 2 < starts.length(); i = i + 3 {
    let id = starts[i].to_int()
    pressed.push(id)
    touch_starts.val.push(
      @core.new_touch_point(id, starts[i + 1], starts[i + 2]),
    )
  }
  let shown = touch_latch.take(down.map(touch => touch.id), pressed)
  let points : Array[@core.TouchPoint] = []
  for id in shown {
    // Where it is now, or where it began when it is over.
    for touch in [..down, ..touch_starts.val.rev()] {
      if touch.id == id {
        points.push(touch)
        break
      }
    }
  }
  touch_starts.val = touch_starts.val.filter(touch => !shown.contains(touch.id))
  points
}

///|
extern "js" fn js_input_pressed_key_count() -> Int32 =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.pressedKeys)) return 0;
  #|   return Math.max(0, Number(state.pressedKeys.length) | 0);
  #| }

///|
extern "js" fn js_input_pressed_key_at(index : Int32) -> Int32 =
  #| (index) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.pressedKeys)) return 0;
  #|   const i = Number(index) | 0;
  #|   if (i < 0 || i >= state.pressedKeys.length) return 0;
  #|   return Number(state.pressedKeys[i] ?? 0) | 0;
  #| }

///|
extern "js" fn js_input_pressed_mouse_button_count() -> Int32 =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.pressedMouseButtons)) return 0;
  #|   return Math.max(0, Number(state.pressedMouseButtons.length) | 0);
  #| }

///|
extern "js" fn js_input_pressed_mouse_button_at(index : Int32) -> Int32 =
  #| (index) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.pressedMouseButtons)) return -1;
  #|   const i = Number(index) | 0;
  #|   if (i < 0 || i >= state.pressedMouseButtons.length) return -1;
  #|   return Number(state.pressedMouseButtons[i] ?? -1) | 0;
  #| }

///|
extern "js" fn js_input_touch_count() -> Int32 =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.touches)) return 0;
  #|   return Math.max(0, Number(state.touches.length) | 0);
  #| }

///|
extern "js" fn js_input_touch_id_at(index : Int32) -> Int32 =
  #| (index) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.touches)) return 0;
  #|   const i = Number(index) | 0;
  #|   if (i < 0 || i >= state.touches.length) return 0;
  #|   const touch = state.touches[i];
  #|   return Number(touch?.id ?? 0) | 0;
  #| }

///|
extern "js" fn js_input_touch_x_at(index : Int32) -> Double =
  #| (index) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.touches)) return 0;
  #|   const i = Number(index) | 0;
  #|   if (i < 0 || i >= state.touches.length) return 0;
  #|   const touch = state.touches[i];
  #|   return Number(touch?.x ?? 0) || 0;
  #| }

///|
extern "js" fn js_input_touch_y_at(index : Int32) -> Double =
  #| (index) => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   if (state == null || !Array.isArray(state.touches)) return 0;
  #|   const i = Number(index) | 0;
  #|   if (i < 0 || i >= state.touches.length) return 0;
  #|   const touch = state.touches[i];
  #|   return Number(touch?.y ?? 0) || 0;
  #| }

///|
extern "js" fn js_input_gamepad_count() -> Int32 =
  #| () => {
  #|   const root=globalThis,state=root.__kaguraWebRuntime??(root.__kaguraWebRuntime={});
  #|   const test=Array.isArray(state.testGamepads)&&state.testGamepads.length>0;
  #|   let pads=[];
  #|   state.gamepadCaptureStatus='ready';
  #|   try {
  #|     const doc=root.document;
  #|     if(test) pads=state.testGamepads;
  #|     else if(typeof root.navigator?.getGamepads!=="function") state.gamepadCaptureStatus='unavailable';
  #|     else if(doc?.hidden) state.gamepadCaptureStatus='hidden';
  #|     else if(typeof doc?.hasFocus==='function'&&!doc.hasFocus()) state.gamepadCaptureStatus='unfocused';
  #|     else pads=root.navigator.getGamepads()??[];
  #|   } catch(error) { state.gamepadCaptureStatus=error?.name==='SecurityError'?'denied':'error'; }
  #|   // Preserve unmapped HID hat sentinels (>1); sticks are clamped after mapping.
  #|   const finite=v=>Number.isFinite(v)?v:0;
  #|   state.gamepadFrame=Array.from(pads??[]).flatMap((pad,index)=>{
  #|     if(!pad||pad.connected===false)return [];
  #|     const buttons=test?Array.from({length:Math.max(17,...(pad.pressedButtons??[]).map(i=>i+1))},(_,i)=>({pressed:pad.pressedButtons?.includes(i)??false,value:pad.pressedButtons?.includes(i)?1:0})):Array.from(pad.buttons??[],b=>({pressed:!!b?.pressed,value:Number.isFinite(b?.value)?Math.max(0,Math.min(1,b.value)):0}));
  #|     return [{index:test?Number(pad.id??index)|0:Number(pad.index??index)|0,id:String(pad.id??''),mapping:test?'standard':String(pad.mapping??''),connected:true,axes:Array.from(pad.axes??[],finite),buttons,pressedButtons:buttons.flatMap((b,i)=>b.pressed?[i]:[])}];
  #|   });
  #|   return state.gamepadFrame.length;
  #| }

///|
extern "js" fn js_input_gamepad_id_at(index : Int32) -> Int32 =
  #| index => globalThis.__kaguraWebRuntime?.gamepadFrame?.[index]?.index ?? -1

///|
extern "js" fn js_input_gamepad_pressed_button_count(
  gamepad_index : Int32,
) -> Int32 =
  #| index => globalThis.__kaguraWebRuntime?.gamepadFrame?.[index]?.pressedButtons.length ?? 0

///|
extern "js" fn js_input_gamepad_pressed_button_at(
  gamepad_index : Int32,
  button_index : Int32,
) -> Int32 =
  #| (index,button) => globalThis.__kaguraWebRuntime?.gamepadFrame?.[index]?.pressedButtons[button] ?? -1

///|
extern "js" fn js_input_gamepad_axis_count(gamepad_index : Int32) -> Int32 =
  #| index => globalThis.__kaguraWebRuntime?.gamepadFrame?.[index]?.axes.length ?? 0

///|
extern "js" fn js_input_gamepad_axis_at(
  gamepad_index : Int32,
  axis_index : Int32,
) -> Double =
  #| (index,axis) => globalThis.__kaguraWebRuntime?.gamepadFrame?.[index]?.axes[axis] ?? 0

///|
fn bridge_web_capture_input(
  active : Bool,
  _tick : Int32,
) -> @core.InputSnapshot {
  if active {
    js_ensure_window_state(web_canvas_selector.val)
    let pressed_keys : Array[Int32] = []
    let key_count = js_input_pressed_key_count()
    for i in 0..<key_count {
      pressed_keys.push(js_input_pressed_key_at(i))
    }
    let pressed_mouse_buttons : Array[Int32] = []
    let mouse_button_count = js_input_pressed_mouse_button_count()
    for i in 0..<mouse_button_count {
      let button = js_input_pressed_mouse_button_at(i)
      if button >= 0 {
        pressed_mouse_buttons.push(button)
      }
    }

    let touches : Array[@core.TouchPoint] = []
    let touch_count = js_input_touch_count()
    for i in 0..<touch_count {
      touches.push(
        @core.new_touch_point(
          js_input_touch_id_at(i),
          js_input_touch_x_at(i),
          js_input_touch_y_at(i),
        ),
      )
    }

    let gamepads : Array[@core.GamepadSnapshot] = []
    let gamepad_count = js_input_gamepad_count()
    for i in 0..<gamepad_count {
      let axes : Array[Double] = []
      let axis_count = js_input_gamepad_axis_count(i)
      for j in 0..<axis_count {
        axes.push(js_input_gamepad_axis_at(i, j))
      }

      let pressed_buttons : Array[Int32] = []
      let button_count = js_input_gamepad_pressed_button_count(i)
      for j in 0..<button_count {
        let button_id = js_input_gamepad_pressed_button_at(i, j)
        if button_id >= 0 {
          pressed_buttons.push(button_id)
        }
      }

      gamepads.push(
        @core.new_gamepad_snapshot(
          js_input_gamepad_id_at(i),
          axes,
          pressed_buttons,
        ),
      )
    }

    let snapshot = @core.new_input_snapshot_full(
      js_input_cursor_x(),
      js_input_cursor_y(),
      js_input_wheel_x(),
      js_input_wheel_y(),
      key_latch.take(
        pressed_keys,
        Array::from_fixed_array(js_take_presses("keyPresses")),
      ),
      mouse_latch.take(
        pressed_mouse_buttons,
        Array::from_fixed_array(js_take_presses("mousePresses")),
      ),
      latch_touches(touches),
      gamepads,
    )
    js_clear_input_wheel()
    snapshot
  } else {
    @core.empty_input_snapshot()
  }
}
