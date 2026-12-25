///|
fn ShipGame::draw_battle(
  self : ShipGame,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  self.fx.shaken(canvas, () => {
    draw_sea(canvas)
    self.at_foe(canvas, () => draw_foe_hull(canvas, battle.foe))
    draw_our_hull(canvas, battle.ship)
    self.at_foe(canvas, () => {
      draw_foe_rooms(canvas, battle, asking=!self.cutscenes.is_playing())
    })
    self.draw_our_rooms(canvas, battle)
    draw_foam(canvas)
    self.draw_shield(
      canvas,
      battle.ship.barrier,
      battle.ship.room(Shield).working(),
      ours=true,
    )
    self.at_foe(canvas, () => {
      self.draw_shield(
        canvas,
        battle.foe.barrier,
        battle.foe.shield_limit(),
        ours=false,
      )
    })
    draw_threats(canvas, battle)
    draw_shots(canvas, battle)
    self.draw_streaks(canvas)
    self.fx.draw(canvas)
  })
  if self.knows_crew() {
    self.draw_crew_bar(canvas, battle)
  }
  self.at_foe(canvas, () => draw_foe_guns(canvas, battle))
  self.draw_panels(canvas, battle)
}

///|
fn ShipGame::draw_crew_bar(
  self : ShipGame,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  let crew = battle.ship.crew
  for i in 0..<crew.length() {
    self.draw_sailor_card(canvas, crew[i], i)
  }
  canvas.button(
    "posts",
    8.0 + crew.length().to_double() * 84.0,
    40.0,
    52.0,
    40.0,
    "持ち場\n[B]",
    hotkey=Char('B'),
  )
}

///|
fn ShipGame::draw_sailor_card(
  self : ShipGame,
  canvas : @kit.Canvas,
  sailor : @sim.Sailor,
  index : Int32,
) -> Unit {
  let x = 8.0 + index.to_double() * 84.0
  let up = sailor.up()
  canvas.button(
    sailor_id(index),
    x,
    40.0,
    80.0,
    40.0,
    "",
    selected=self.hand == index,
    hotkey=letter("ZXCV", index),
    color=ui.button,
  )
  canvas.tile(
    role_icon(sailor.role),
    x + 3.0,
    42.0,
    if up {
      role_color(sailor.role)
    } else {
      faded
    },
  )
  canvas.text(
    x + 38.0,
    44.0,
    role_name(sailor.role),
    color=if up { ui.ink } else { ui.dim },
  )
  if up {
    let color = if sailor.hp < 40.0 { ui.bad } else { ui.good }
    canvas.bar(x + 38.0, 66.0, 36.0, 6.0, sailor.hp / 100.0, color)
  } else {
    canvas.text(x + 38.0, 61.0, seconds(sailor.down), color=ui.bad)
  }
}

///|
/// Every enemy gun, how far it is loaded, and how long it needs.
fn draw_foe_guns(canvas : @kit.Canvas, battle : @sim.Battle) -> Unit {
  let foe = battle.foe
  let h = foe.guns.length().to_double() * 20.0 + 6.0
  let x = 718.0
  canvas.rect(x, 38.0, 234.0, h, ui.page, alpha=0.75)
  for i, gun in foe.guns {
    let y = 41.0 + i.to_double() * 20.0
    let count = if gun.stats.count > 1 { " \{gun.stats.count}発" } else { "" }
    canvas.text(
      x + 6.0,
      y + 1.0,
      shell_name(gun.stats.shell) + count,
      color=shell_color(gun.stats.shell),
    )
    let ratio = gun.load / gun.stats.period.to_double()
    let aiming = gun.aiming()
    let color = if aiming { ui.bad } else { ui.orange }
    canvas.bar(x + 106.0, y + 5.0, 68.0, 9.0, ratio, color)
    canvas.text(
      x + 228.0,
      y + 1.0,
      seconds(foe.ticks_left(gun)),
      align=Right,
      color=if aiming { ui.bad } else { ui.dim },
    )
  }
}
