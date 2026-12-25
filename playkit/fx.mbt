///|
priv struct Pop {
  text : String
  x : Double
  y : Double
  color : Int32
  size : Double
  outline : Bool
  mut age : Int32
}

///|
priv struct Spark {
  mut x : Double
  mut y : Double
  vx : Double
  mut vy : Double
  size : Double
  color : Int32
  life : Int32
  mut age : Int32
}

///|
/// Feedback that does not affect the rules: rising numbers, sparks and shake.
struct Fx {
  pops : Array[Pop]
  sparks : Array[Spark]
  rng : @random.Rng
  mut shake : Double
}

///|
pub fn Fx::new() -> Fx {
  { pops: [], sparks: [], rng: @random.Rng::new(7), shake: 0.0, }
}

///|
let pop_life : Int32 = 48

///|
/// A short text that rises and fades from its center. `outline` makes it
/// bold with a dark edge all around, for grounds that are pictures.
pub fn Fx::pop(
  self : Fx,
  x : Double,
  y : Double,
  text : String,
  color : Int32,
  size~ : Double = 1.0,
  outline~ : Bool = false,
) -> Unit {
  // Two numbers from one hit should not print over each other.
  let mut y = y
  for other in self.pops {
    if other.age < 10 &&
      (other.x - x).abs() < 40.0 &&
      (other.y - y).abs() < 14.0 {
      y -= 16.0
    }
  }
  self.pops.push({ text, x, y, color, size, outline, age: 0, })
}

///|
pub fn Fx::burst(
  self : Fx,
  x : Double,
  y : Double,
  color : Int32,
  count~ : Int32 = 8,
  speed~ : Double = 2.4,
) -> Unit {
  for _ in 0..<count {
    let angle = self.rng.unit() * @math.PI * 2.0
    let force = speed * (0.4 + self.rng.unit() * 0.8)
    self.sparks.push({
      x,
      y,
      vx: @math.cos(angle) * force,
      vy: @math.sin(angle) * force - 0.6,
      size: 2.0 + self.rng.below(3).to_double(),
      color,
      life: self.rng.range(16, 32),
      age: 0,
    })
  }
}

///|
/// Shake the scene by about this many pixels. Wrap the scene, not the HUD, in
/// `shaken`.
pub fn Fx::shake(self : Fx, pixels : Double) -> Unit {
  self.shake = self.shake.max(pixels)
}

///|
pub fn Fx::step(self : Fx) -> Unit {
  for pop in self.pops {
    pop.age += 1
  }
  for spark in self.sparks {
    spark.age += 1
    spark.x += spark.vx
    spark.y += spark.vy
    spark.vy += 0.12
  }
  self.pops.retain(pop => pop.age < pop_life)
  self.sparks.retain(spark => spark.age < spark.life)
  self.shake = if self.shake < 0.5 { 0.0 } else { self.shake * 0.86 }
}

///|
pub fn Fx::clear(self : Fx) -> Unit {
  self.pops.clear()
  self.sparks.clear()
  self.shake = 0.0
}

///|
/// Draw `scene` displaced by the current shake.
pub fn Fx::shaken(self : Fx, canvas : Canvas, scene : () -> Unit) -> Unit {
  let phase = canvas.tick.to_double()
  canvas.shifted(
    (@math.sin(phase * 2.3) * self.shake).round(),
    (@math.cos(phase * 3.1) * self.shake).round(),
    scene,
  )
}

///|
pub fn Fx::draw(self : Fx, canvas : Canvas) -> Unit {
  for spark in self.sparks {
    let left = 1.0 - spark.age.to_double() / spark.life.to_double()
    canvas.rect(
      spark.x,
      spark.y,
      spark.size,
      spark.size,
      spark.color,
      alpha=left,
    )
  }
  for pop in self.pops {
    let age = pop.age.to_double() / pop_life.to_double()
    let rise = 26.0 * (1.0 - (1.0 - age) * (1.0 - age))
    let alpha = if age < 0.6 { 1.0 } else { (1.0 - age) / 0.4 }
    let y = (pop.y - rise).round()
    canvas.passing.push(pop.text)
    // A dark copy keeps the text readable on any ground. Neither copy is
    // recorded as UI text: they overlap things by design.
    let shades : Array[(Double, Double)] = if pop.outline {
      // Around strokes that are drawn twice, one pixel apart.
      [
        (-1.0, -1.0),
        (0.0, -1.0),
        (1.0, -1.0),
        (2.0, -1.0),
        (-1.0, 0.0),
        (2.0, 0.0),
        (-1.0, 1.0),
        (0.0, 1.0),
        (1.0, 1.0),
        (2.0, 1.0),
      ]
    } else {
      [(1.0, 1.0)]
    }
    for shade in shades {
      canvas.write(
        pop.x + shade.0,
        y + shade.1,
        pop.text,
        night,
        pop.size,
        Center,
        alpha,
      )
      |> ignore
    }
    canvas.write(pop.x, y, pop.text, pop.color, pop.size, Center, alpha)
    |> ignore
    if pop.outline {
      canvas.write(pop.x + 1.0, y, pop.text, pop.color, pop.size, Center, alpha)
      |> ignore
    }
  }
}
