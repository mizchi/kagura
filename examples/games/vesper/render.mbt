///|
fn App::sparks(self : App, t : Double) -> Unit {
  let glow = self.glow
  glow.data.clear()
  for i in 0..<12 {
    let p = @sim.facing(i.to_double() * @math.PI / 6)
      .scale(13.1)
      .add(v(0, 1.6, 0))
    for j in 0..<5 {
      let a = i.to_double() + j.to_double() * 3.22
      let h = (a + t * 1.2) % 1.72
      let q = p.add(v(@math.sin(a) * 0.33 + h * 0.1, h, @math.cos(a) * 0.29))
      glow.link(q, q.add(v(0.014, 0.064, 0)), 0.014, 0xffbd39)
    }
  }
  for i in 1..<=152 {
    let a = i.to_double()
    let p = v(
      noise(i) * 26 - 13 + @math.sin(t + a),
      (noise(i + 301) * 7 + t * 0.37) % 7,
      noise(i + 221) * 26 - 13,
    )
    let h = 0.006 + 0.012 * noise(i + 22)
    glow.link(
      p,
      p.add(v(h, h * 1.8, 0)),
      h * 0.63,
      if i % 3 == 0 {
        0xff712a
      } else {
        0xffc965
      },
    )
  }
}

///|
fn App::draw(
  self : App,
  ctx : @engine.EngineContext,
) -> Array[@gfx.DrawTrianglesCommand] {
  let g = self.duel
  let t = g.ticks.to_double() / 60
  let camera = @devtools3d.view_camera(
    g.camera(ctx.screen_w.to_double() / ctx.screen_h.to_double()),
  )
  let vp = camera.view_projection_matrix()
  let drawn = @scene3d.DrawnScene::new(camera)
  for p in self.scene.placed {
    drawn.add(p.name, p.model, id=p.id, mesh=p.mesh)
  }
  let commands = [
    @draw3d.new_sky_draw_command(
      ctx.dst,
      self.sky_shader,
      self.sky,
      vp,
      camera.position,
      @draw3d.SkySettings::default(),
    ),
  ]
  let p = g.hero.pos
  let b = g.warden.pos
  // Custom instance shader uses the light slots for two contact shadows and wind.
  // DirectionalLight normalizes (x,z,1), recovered by dividing xy by z.
  let uniforms = @light3d.LightingEnvironment::new(
    @light3d.DirectionalLight::new(v(b.x, b.z, 1), camera.position, 1),
    @light3d.AmbientLight::new(v(p.x, p.z, t), 1),
  )
  self.sparks(t)
  let fx = @fx3d.Batch::new(camera.view_matrix(), double_sided=true)
  if g.burst is Some(burst) {
    impact_sparks(fx, burst, camera.position)
  }
  for
    group in [
      self.scene.batches,
      self.hero.pose(g.hero, false, t, fx, drawn, shield=self.shield),
      self.boss.pose(g.warden, true, t, fx, drawn, hit?=g.burst),
      [self.glow],
    ] {
    for batch in group {
      batch.data.append_draw_commands(
        ctx.dst,
        self.shader,
        ctx.screen_w,
        ctx.screen_h,
        vp,
        uniforms,
        commands,
      )
    }
  }
  fx.append_draw_command(
    commands,
    ctx.dst,
    self.fx_shader,
    ctx.screen_w,
    ctx.screen_h,
    vp,
  )
  drawn.publish()
  self.hud(vp)
  commands
}
