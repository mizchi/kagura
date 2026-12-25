///|
fn field_of(json : Json, name : String) -> Json? {
  match json {
    Object(fields) => fields.get(name)
    _ => None
  }
}

///|
fn text_field(json : Json, name : String) -> String {
  if field_of(json, name) is Some(String(text)) {
    text
  } else {
    ""
  }
}

///|
fn number_field(json : Json, name : String, fallback : Double) -> Double {
  if field_of(json, name) is Some(Number(value, ..)) {
    value
  } else {
    fallback
  }
}
