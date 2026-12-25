///|
/// The things that can be placed, two in a row.
fn Factory::draw_palette(self : Factory, canvas : @kit.Canvas) -> Unit {
  let (x, y) = self.draw_card(canvas, 0, "lay", Lay, '1')
  for direction in [0, 2] {
    draw_arm(canvas, x + 20.0, y + 21.0, direction, 9.0, belt_edge)
  }
  draw_chevron(canvas, x + 14.0, y + 21.0, 0, ui.ink)
  draw_chevron(canvas, x + 26.0, y + 21.0, 0, ui.ink)
  let money = self.world.money
  draw_card_text(canvas, x, y, "ベルト", "\{@sim.belt_cost}", '1', money > 0)
  for i, kind in @sim.kinds {
    self.draw_kind_card(canvas, kind, i + 1, ['2', '3', '4', '5'][i])
  }
  let (x, y) = self.draw_card(canvas, 5, "take", Take, 'X', color=ui.stop)
  canvas.tile((40, 13), x + 4.0, y + 5.0, ui.bad)
  draw_card_text(canvas, x, y, "撤去", "全額", 'X', true)
}

///|
/// The button of a card. Returns its top left corner.
fn Factory::draw_card(
  self : Factory,
  canvas : @kit.Canvas,
  index : Int32,
  id : String,
  tool : Tool,
  key : Char,
  enabled~ : Bool = true,
  color~ : Int32 = ui.button,
) -> (Double, Double) {
  let x = side_x + (index % 2).to_double() * 110.0
  let y = 136.0 + (index / 2).to_double() * 48.0
  canvas.button(
    id,
    x,
    y,
    106.0,
    42.0,
    "",
    enabled~,
    selected=self.tool == tool,
    hotkey=Char(key),
    color~,
  )
  (x, y)
}

///|
/// Name, price and key on a card. The price is red when there is no money for
/// it.
fn draw_card_text(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  name : String,
  price : String,
  key : Char,
  affordable : Bool,
) -> Unit {
  let color = if affordable { ui.gold } else { ui.bad }
  canvas.text(x + 40.0, y + 5.0, name)
  canvas.text(x + 40.0, y + 23.0, price, color~)
  canvas.text(x + 101.0, y + 23.0, "[\{key}]", align=Right, color=ui.soft)
}

///|
fn Factory::draw_kind_card(
  self : Factory,
  canvas : @kit.Canvas,
  kind : @sim.Kind,
  index : Int32,
  key : Char,
) -> Unit {
  let world = self.world
  let enabled = world.unlocked(kind)
  let (x, y) = self.draw_card(
    canvas,
    index,
    build_id(kind),
    Build(kind),
    key,
    enabled~,
  )
  if !enabled {
    let when = if kind == Miner {
      "次に"
    } else {
      "注文\{kind.unlocked_at() + 1}"
    }
    canvas.tile((0, 10), x + 4.0, y + 5.0, ui.dim)
    canvas.text(x + 40.0, y + 5.0, kind.name(), color=ui.dim)
    canvas.text(x + 40.0, y + 23.0, when, color=ui.dim)
    return
  }
  let product = world.fresh_product()
  draw_face(canvas, kind, product, x + 20.0, y + 21.0, 0.3, true)
  let cost = world.place_cost(kind)
  draw_card_text(canvas, x, y, kind.name(), "\{cost}", key, world.money >= cost)
}
