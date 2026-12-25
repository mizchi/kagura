///|
/// Draw a game the way a player would see it, and fail when a text has a
/// character the font cannot draw: it would be a blank on the screen.
pub fn[G : @kit.Game] look(
  game : G,
  pointer~ : (Double, Double) = (-1.0, -1.0),
) -> @kit.Canvas raise {
  let canvas = @kit.Canvas::new(pointer~, theme=@kit.Game::theme(game))
  @kit.Game::draw(game, canvas)
  for text in canvas.texts() {
    assert_eq((@kit.missing_glyphs(text), text), ("", text))
  }
  canvas
}

///|
/// A spot that a press in its middle would reach now, or None when it is
/// missing, disabled or covered.
fn[G : @kit.Game] ready(game : G, id : String) -> @kit.Spot? raise {
  let canvas = look(game)
  guard canvas.spots().iter().find_first(spot => spot.id == id) is Some(spot) &&
    spot.enabled &&
    canvas.spot_at(spot.x + spot.w / 2.0, spot.y + spot.h / 2.0) is Some(top) &&
    top.id == id else {
    return None
  }
  Some(spot)
}

///|
/// Whether the player can press this spot now.
pub fn[G : @kit.Game] offers(game : G, id : String) -> Bool raise {
  ready(game, id) is Some(_)
}

///|
/// Press a spot in its middle, and fail when the player could not.
pub fn[G : @kit.Game] press(game : G, id : String) -> Unit raise {
  guard ready(game, id) is Some(spot) else { fail("\{id} cannot be pressed") }
  click(game, id, x=spot.x + spot.w / 2.0, y=spot.y + spot.h / 2.0)
}

///|
/// Tell the game that a spot was pressed, whether or not it is on the screen.
/// `x` and `y` are for boards that ask where.
pub fn[G : @kit.Game] click(
  game : G,
  id : String,
  x~ : Double = -1.0,
  y~ : Double = -1.0,
) -> Unit {
  @kit.Game::step(game, { ..@kit.Frame::clicking(id), x, y, })
}

///|
pub fn[G : @kit.Game] wait(game : G, steps : Int32) -> Unit {
  for _ in 0..<steps {
    @kit.Game::step(game, @kit.Frame::idle())
  }
}

///|
/// Fail when a text needs more than `lines` lines of this width.
pub fn fits(text : String, width : Double, lines~ : Int32 = 2) -> Unit raise {
  assert_eq((@kit.wrap(text, width).length() <= lines, text), (true, text))
}

///|
/// Watch a cutscene to its end, turning the pages, and then again for each step
/// it took, skipping it there. Fails when a text cannot be drawn or leaves the
/// screen, when an `until` runs out of time, and when the game is not the same
/// after a skip.
///
/// `start` makes a game in which the scene plays. `state` is what has to be the
/// same: the snapshot, unless something in it goes on by itself, such as a clock.
pub fn[G : @kit.Game, V] watch(
  start : () -> G raise,
  cutscenes : (G) -> @kit.Cutscenes[V],
  state~ : (G) -> String = @kit.Game::snapshot,
) -> Unit raise {
  let listen = (game, tick) => {
    let frame = if tick % 20 == 0 {
      @kit.Frame::typing(Space)
    } else {
      @kit.Frame::idle(tick~)
    }
    @kit.Game::step(game, frame)
  }
  let game = start()
  assert_true(cutscenes(game).is_playing(), msg="no scene plays")
  for tick = 0; cutscenes(game).is_playing() && tick < limit; tick = tick + 1 {
    assert_eq(look(game).problems(), [])
    listen(game, tick)
  }
  let uneven = @cutscene.uneven_skips(
    start,
    director=game => cutscenes(game).director,
    step=listen,
    state~,
    limit~,
  )
  if uneven is [(tick, skipped), ..] {
    fail(
      "skipped after \{tick} steps, the game is not the same. Watched: \{state(game)} Skipped: \{skipped}",
    )
  }
}

///|
/// A minute.
let limit : Int32 = 3600
