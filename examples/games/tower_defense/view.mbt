///|
let grass : Int32 = 0x2f5139

///|
let road : Int32 = 0x8a7350

///|
impl @kit.Game for TowerDefense with fn draw(self, canvas) {
  let camera = self.cutscenes.view(@kit.Camera::new())
  canvas.through(camera, () => self.draw_play(canvas))
  match self.screen.current() {
    Title => draw_title(canvas)
    Over => {
      let won = self.world.status == Won
      @kit.result_card(
        canvas,
        won~,
        title=if won { "砦を守り切った" } else { "砦が落ちた" },
        lines=self.review(),
      )
    }
    Play => ()
  }
  self.cutscenes.draw(canvas)
}

///|
/// The board and everything around it: a scene looks at all of it.
fn TowerDefense::draw_play(self : TowerDefense, canvas : @kit.Canvas) -> Unit {
  canvas.rect(0.0, 0.0, 960.0, 540.0, ui.page)
  self.fx.shaken(canvas, () => {
    draw_ground(canvas)
    if self.world.wave == 0 {
      draw_route(canvas)
    }
    let (x, y) = board.point(@sim.road_point(@sim.road_length))
    canvas.tile((6, 19), x - 24.0, y - 30.0, ui.ink, size=3.0)
    self.draw_traces(canvas)
    for tower in self.world.towers {
      self.draw_tower(canvas, tower)
    }
    for enemy in self.world.enemies {
      self.draw_enemy(canvas, enemy)
    }
    self.fx.draw(canvas)
  })
  let hovering = board.area(canvas, "board")
  if hovering && self.screen.current() == Play && !self.cutscenes.is_playing() {
    self.draw_cursor(canvas)
  }
  self.draw_status(canvas)
  self.draw_side(canvas)
  self.notice.bar(canvas, board.x, 486.0, 720.0, 46.0, hint=() => self.hint())
}

///|
fn draw_title(canvas : @kit.Canvas) -> Unit {
  @kit.title_card(
    canvas,
    title="峠の砦",
    goal="10回の波から城を守るタワーディフェンス。敵を通すと城の耐久が減り、0になると負けです。",
    steps=[
      {
        icon: tower_icon(Bow),
        color: tower_color(Bow),
        text: "道のそばに塔を建てる。敵は左上から入り、右下の城まで歩きます。",
      },
      {
        icon: (41, 4),
        color: ui.gold,
        text: "敵を倒すとゴールドが入る。塔を増やすか、建てた塔をクリックして強化します。",
      },
      {
        icon: (20, 5),
        color: 0xc9b79c,
        text: "危なくなったら投石。敵をクリックすると、全部の塔がその敵を狙います。",
      },
    ],
    controls="マウスかタッチ  /  1 2 3 塔   Q 投石   Space 波   F 早送り   M 消音",
  )
}

///|
fn draw_ground(canvas : @kit.Canvas) -> Unit {
  let cell = board.cell
  for row in 0..<board.rows {
    for column in 0..<board.columns {
      let (x, y) = board.corner(column, row)
      if @sim.is_road(column, row) {
        canvas.rect(x, y, cell, cell, road)
        draw_verge(canvas, column, row)
      } else {
        let shade = if (column + row) % 2 == 0 {
          grass
        } else {
          @kit.darken(grass, 0.08)
        }
        canvas.rect(x, y, cell, cell, shade)
        let tuft = (column * 7 + row * 13) % 5
        if tuft < 2 {
          canvas.tile((5 + tuft, 0), x + 8.0, y + 8.0, 0x3f6448)
        }
      }
    }
  }
}

///|
/// Edge a cell of road where it meets grass.
fn draw_verge(canvas : @kit.Canvas, column : Int32, row : Int32) -> Unit {
  let edge = @kit.darken(road, 0.35)
  let cell = board.cell
  let (x, y) = board.corner(column, row)
  let meets_grass = (dx, dy) => {
    @sim.grid.contains(column + dx, row + dy) &&
    !@sim.is_road(column + dx, row + dy)
  }
  if meets_grass(0, -1) {
    canvas.rect(x, y, cell, 4.0, edge)
  }
  if meets_grass(0, 1) {
    canvas.rect(x, y + cell - 4.0, cell, 4.0, edge)
  }
  if meets_grass(-1, 0) {
    canvas.rect(x, y, 4.0, cell, edge)
  }
  if meets_grass(1, 0) {
    canvas.rect(x + cell - 4.0, y, 4.0, cell, edge)
  }
}

///|
/// Arrows along the road, showing where they come from and where they go.
fn draw_route(canvas : @kit.Canvas) -> Unit {
  let drift = (canvas.tick / 2 % 48).to_double() / 48.0
  for i in 0..<(@sim.road_length.to_int() / 2) {
    let at = i.to_double() * 2.0 + 1.0 + drift * 2.0
    let (x, y) = board.point(@sim.road_point(at))
    let (nx, ny) = board.point(@sim.road_point(at + 0.1))
    let icon = if nx > x + 1.0 {
      (24, 20)
    } else if nx < x - 1.0 {
      (26, 20)
    } else if ny > y {
      (25, 20)
    } else {
      (23, 20)
    }
    canvas.tile(icon, x - 8.0, y - 8.0, 0xd9c79c, size=1.0)
  }
}

///|
fn TowerDefense::draw_tower(
  self : TowerDefense,
  canvas : @kit.Canvas,
  tower : @sim.Tower,
) -> Unit {
  let (x, y) = board.point(tower.center())
  let color = tower_color(tower.kind)
  canvas.rect(x - 20.0, y - 14.0, 40.0, 36.0, 0x222a3c)
  canvas.rect(x - 20.0, y - 20.0, 40.0, 36.0, 0x4b5672)
  canvas.frame(x - 20.0, y - 20.0, 40.0, 36.0, 0x7d8bb0)
  canvas.tile(tower_icon(tower.kind), x - 16.0, y - 18.0, color)
  for i in 0..<tower.level {
    canvas.rect(x - 14.0 + i.to_double() * 10.0, y + 14.0, 8.0, 5.0, ui.gold)
  }
  if self.tool is Inspect(chosen) && physical_equal(chosen, tower) {
    let range = tower.stats().range * board.cell
    canvas.circle(x, y, range, ui.ink, alpha=0.1)
    canvas.ring(x, y, range, ui.gold)
    canvas.frame(x - 24.0, y - 24.0, 48.0, 48.0, ui.gold)
  }
}

///|
fn TowerDefense::draw_enemy(
  self : TowerDefense,
  canvas : @kit.Canvas,
  enemy : @sim.Enemy,
) -> Unit {
  let (x, y) = board.point(enemy.position())
  let size = match enemy.kind {
    Ogre => 3.0
    Rat => 1.0
    _ => 2.0
  }
  let half = 8.0 * size
  let bob = if (canvas.tick / 7 + enemy.id) % 2 == 0 { 0.0 } else { -2.0 }
  let color = if enemy.chilled > 0 { 0x8fd8ff } else { enemy_color(enemy.kind) }
  // Rats and wolves are drawn facing left.
  let (ahead, _) = board.point(@sim.road_point(enemy.walked + 0.05))
  let flip = (enemy.kind == Rat || enemy.kind == Wolf) && ahead > x
  canvas.circle(x, y + half - 2.0, half * 0.7, 0x000000, alpha=0.25)
  let icon = enemy_icon(enemy.kind)
  canvas.tile(icon, x - half, y - half + bob, color, size~, flip~)
  if enemy.hp < enemy.max_hp {
    let w = half * 1.8
    let left = enemy.hp.to_double() / enemy.max_hp.to_double()
    canvas.bar(x - w / 2.0, y - half - 8.0, w, 4.0, left, ui.good)
  }
  if enemy.id == self.world.focus {
    canvas.tile((25, 14), x - 24.0, y - 24.0, ui.bad, size=3.0)
  }
}

///|
/// What each shot leaves behind; `age` runs from 0 to 1.
fn TowerDefense::draw_traces(self : TowerDefense, canvas : @kit.Canvas) -> Unit {
  self.traces.each((trace, age) => {
    let (x0, y0) = board.point(trace.from)
    let (x1, y1) = board.point(trace.to)
    let color = tower_color(trace.kind)
    match trace.kind {
      Bow =>
        if age < 0.5 {
          canvas.line(x0, y0 - 8.0, x1, y1, color, alpha=1.0 - age * 1.6)
        }
      Cannon => {
        if age < 0.35 {
          canvas.line(x0, y0 - 8.0, x1, y1, color, width=5.0, alpha=0.7)
        }
        let radius = @sim.splash * board.cell * (0.4 + age * 0.6)
        canvas.circle(x1, y1, radius, color, alpha=0.55 * (1.0 - age))
      }
      Frost => {
        let radius = (20.0 + age * 90.0).min(120.0)
        canvas.ring(x0, y0, radius, color, width=4.0, alpha=1.0 - age)
      }
    }
  })
}

///|
/// Show what a click would do at the pointed cell.
fn TowerDefense::draw_cursor(self : TowerDefense, canvas : @kit.Canvas) -> Unit {
  let (px, py) = canvas.pointer()
  let cell = board.cell
  let (column, row) = board.cell_at(px, py)
  let (left, top) = board.corner(column, row)
  let (x, y) = board.center(column, row)
  match self.tool {
    Throw => {
      canvas.circle(px, py, 60.0, ui.orange, alpha=0.25)
      canvas.ring(px, py, 60.0, ui.orange, width=3.0)
    }
    Place(kind) if self.world.tower_at(column, row) is None =>
      if !@sim.is_road(column, row) {
        let fine = self.world.build_problem(kind, column, row) == ""
        let color = if fine { ui.good } else { ui.bad }
        let range = kind.stats(1).range * cell
        canvas.circle(x, y, range, color, alpha=0.12)
        canvas.ring(x, y, range, color)
        canvas.frame(left, top, cell, cell, color)
        canvas.tile(tower_icon(kind), x - 16.0, y - 16.0, color, alpha=0.7)
      }
    _ => canvas.frame(left, top, cell, cell, ui.ink, alpha=0.5)
  }
}

///|
fn TowerDefense::draw_status(self : TowerDefense, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  canvas.tile((39, 10), 10.0, 6.0, ui.bad)
  canvas.text(
    48.0,
    14.0,
    "城の耐久 \{world.lives}",
    color=if world.lives <= 4 { ui.bad } else { ui.ink },
  )
  canvas.tile((41, 4), 170.0, 6.0, ui.gold)
  canvas.text(208.0, 14.0, "\{world.gold} ゴールド", color=ui.gold)
  if world.relief > 0 {
    canvas.text(330.0, 14.0, "救援費 \{world.relief}", color=ui.good)
  }
  canvas.text(
    728.0,
    14.0,
    "第\{world.wave}波 / \{@sim.waves.length()}",
    align=Right,
  )
  let left = world.enemies.length() + world.waiting()
  if left > 0 {
    canvas.text(610.0, 14.0, "残りの敵 \{left}", align=Right, color=ui.dim)
  }
}
