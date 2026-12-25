///|
pub let night : Int32 = 0x0d111c

///|
pub let ink : Int32 = 0xf4f1e4

///|
/// Secondary text. Still 4.5:1 on the panel color.
pub let dim : Int32 = 0x9aa5bd

///|
pub let gold : Int32 = 0xffd166

///|
pub let good : Int32 = 0x7bd88f

///|
pub let bad : Int32 = 0xff6b6b

///|
pub let sky : Int32 = 0x6cc4ff

///|
pub let violet : Int32 = 0xc79bff

///|
pub let orange : Int32 = 0xff9f5a

///|
pub let panel_fill : Int32 = 0x1a2133

///|
pub let panel_border : Int32 = 0x3b4663

///|
pub let button_fill : Int32 = 0x2f4a7a

///|
pub let disabled_fill : Int32 = 0x222838

///|
/// Blend two colors; 0 gives `a`, 1 gives `b`.
pub fn mix(a : Int32, b : Int32, amount : Double) -> Int32 {
  let amount = amount.max(0.0).min(1.0)
  let mut color = 0
  for shift in [16, 8, 0] {
    let from = ((a >> shift) & 255).to_double()
    let to = ((b >> shift) & 255).to_double()
    color = color | ((from + (to - from) * amount).to_int() << shift)
  }
  color
}

///|
pub fn lighten(color : Int32, amount : Double) -> Int32 {
  mix(color, 0xffffff, amount)
}

///|
pub fn darken(color : Int32, amount : Double) -> Int32 {
  mix(color, 0x000000, amount)
}
