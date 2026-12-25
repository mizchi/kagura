///|
let ui : @kit.Theme = @kit.terminal

///|
impl @kit.Game for Rogue with fn theme(_self) {
  ui
}
