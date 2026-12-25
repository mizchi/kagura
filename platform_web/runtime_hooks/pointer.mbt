///|
/// Pointer input contract shared across backends. Browser installations on the
/// same canvas share one buffer; unsupported hosts return None when polled.
struct WebPointerInput {
  handle : Int32
}

///|
pub fn WebPointerInput::new(selector~ : String = "#app") -> WebPointerInput {
  { handle: create_pointer_input(selector), }
}

///|
/// Consume one press/release/cancel edge before sampling the latest movement.
/// Coordinates are mapped from the canvas CSS box to the requested viewport.
pub fn WebPointerInput::poll(
  self : WebPointerInput,
  width~ : Double,
  height~ : Double,
) -> @ui.UIPointerFrame? {
  let values = poll_pointer_input(self.handle, width, height)
  if values.length() == 0 {
    return None
  }
  Some(
    @ui.UIPointerFrame::new(
      if values[6] == 0.0 {
        @ui.Mouse
      } else {
        @ui.Touch(values[7].to_int())
      },
      values[0],
      values[1],
      pressed=values[2] == 1.0,
      released=values[3] == 1.0,
      down=values[4] == 1.0,
      cancelled=values[5] == 1.0,
    ),
  )
}

///|
pub fn WebPointerInput::dispose(self : WebPointerInput) -> Unit {
  dispose_pointer_input(self.handle)
}

///|
/// Size of the game canvas on the page in CSS pixels. `None` where no page
/// shows it, such as a native window.
pub fn canvas_css_size() -> (Double, Double)? {
  let size = read_canvas_css_size()
  if size.length() == 2 && size[0] > 0.0 && size[1] > 0.0 {
    Some((size[0], size[1]))
  } else {
    None
  }
}

///|
/// Cursor position in the game's own viewport. The browser reports it in the
/// CSS pixels of a canvas that the page may show at another size; a native
/// window already reports it in the viewport's units.
pub fn cursor_in_viewport(
  input : @core.InputSnapshot,
  width~ : Double,
  height~ : Double,
) -> (Double, Double) {
  match canvas_css_size() {
    Some((css_width, css_height)) =>
      (input.cursor_x * width / css_width, input.cursor_y * height / css_height)
    None => (input.cursor_x, input.cursor_y)
  }
}
