///|
test "play tells script lines from the project" {
  let expected : PlayOptions = {
    project: Some("my-game"),
    lines: ["click start", "shot a.png"],
    seed: 1,
    start: None,
    store: None,
    browser: false,
    url: None,
    build: true,
  }
  assert_eq(
    parse_args(["play", "click start", "my-game", " shot a.png"]),
    Ok(Play(expected)),
  )
  assert_eq(
    parse_args([
      "play", "wait 3", "--seed", "7", "--url", "http://127.0.0.1:1/", "--no-build",
    ]),
    Ok(
      Play({
        ..expected,
        project: None,
        lines: ["wait 3"],
        seed: 7,
        browser: true,
        url: Some("http://127.0.0.1:1/"),
        build: false,
      }),
    ),
  )
  assert_eq(
    parse_args(["play", "press", "wait 3", "release", "--start", "fog"]),
    Ok(
      Play({
        ..expected,
        project: None,
        lines: ["press", "wait 3", "release"],
        start: Some("fog"),
      }),
    ),
  )
  for
    wrong in [
      ["play", "a", "b"],
      ["play", "--seed", "0"],
      ["play", "--seed"],
      ["play", "--start", "--browser"],
      ["play", "--store", "a.json", "--store", "b.json"],
      ["play", "--url", "file:///x"],
      ["play", "--fast"],
    ] {
    assert_true(parse_args(wrong) is Err(_))
  }
}
