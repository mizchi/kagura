///|
/// A number of tenths with its decimal point: 125 is "12.5".
pub fn tenths(value : Int32) -> String {
  "\{value / 10}.\{value % 10}"
}

///|
/// A count of sixtieths as "minutes:seconds", or minutes as "hours:minutes".
pub fn clock(value : Int32) -> String {
  let rest = value % 60
  "\{value / 60}:\{if rest < 10 { "0" } else { "" }}\{rest}"
}

///|
/// The numbers in a spot id after `prefix`: for "cell", both "cell 3 12" and
/// "cell_3_12" give `[3, 12]`. Empty for the id of something else.
pub fn spot_numbers(id : String, prefix : String) -> Array[Int32] {
  guard id.strip_prefix(prefix) is Some(rest) && rest != "" else { return [] }
  let numbers : Array[Int32] = []
  for i, part in rest.replace_all(old="_", new=" ").split(" ").to_array() {
    if i == 0 && part == "" {
      continue
    }
    guard part != "" && part.iter().all(ch => ch is ('0'..<='9')) else {
      return []
    }
    numbers.push(
      part.iter().fold(init=0, (sum, ch) => sum * 10 + (ch.to_int() - '0')),
    )
  }
  numbers
}

///|
/// The value between `from` and `to` at `t`: 0 is `from`, 1 is `to`.
pub fn lerp(from : Double, to : Double, t : Double) -> Double {
  from + (to - from) * t
}

///|
/// Move `from` toward `to` by a fraction each step.
pub fn approach(from : Double, to : Double, amount : Double) -> Double {
  if (to - from).abs() < 0.01 {
    to
  } else {
    from + (to - from) * amount
  }
}

///|
/// Move `from` toward `to` by at most `step`.
pub fn slide(from : Double, to : Double, step : Double) -> Double {
  if (to - from).abs() <= step {
    to
  } else if to > from {
    from + step
  } else {
    from - step
  }
}
