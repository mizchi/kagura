///|
#derive(ToJson)
struct TutorialView {
  step : Int32
  total : Int32
  title : String
  objective : String
  bearing : Double
  can_dodge : Bool
  can_bind : Bool
}

///|
pub extend TutorialView with ToJson::{to_json}

///|
fn GameState::tutorial_view(self : GameState) -> TutorialView? {
  let w = self.world
  guard w.journey.road_progress() is Some((step, total)) else { return None }
  let (title, objective) = match w.journey {
    @game.FindBeacon =>
      ("灯を追う", "石畳を進み、金色の光に入る")
    @game.FirstHunt => ("最初の獲物", "通常攻撃で魔物を倒す")
    @game.LearnDodge =>
      ("回避を習得", "進みたい方向に一度転がる")
    @game.ReachCourt => ("技の祭壇", "次の金色の光に入る")
    @game.LearnArt => {
      let art = self.hunter_action_view(w.archetype.signature_key())
      (
        art.name + "を習得",
        match w.archetype {
          @game.Melee => "長押しで回転しながら敵に近づく"
          @game.Mage => "敵の近くで雷を連鎖させる"
          @game.Ranger => "敵を追う弾を放つ"
          @game.Summoner => "炎の頭蓋を呼び出す"
        },
      )
    }
    @game.ClearCourt => ("技の祭壇", "残った魔物を倒す")
    @game.BindArt =>
      ("戦い方を選ぶ", "「技と成長」で空き枠に技をセット")
    @game.PackHunt =>
      ("最後の試練", "奥の広場で魔物の群れを倒す")
    @game.LeaveRoad =>
      ("森への門", "金色の光に入って旅立つ ・ 報酬 1 SP")
    _ => return None
  }
  let (x, z) = if w.journey == @game.PackHunt ||
    w.journey == @game.ClearCourt ||
    w.journey == @game.FirstHunt {
    let mut target = w.journey.beacon()
    let mut nearest = 1.0e12
    for enemy in w.enemies {
      if !enemy.alive {
        continue
      }
      let dx = enemy.x - w.player.x
      let dz = enemy.y - w.player.y
      let d = dx * dx + dz * dz
      if d < nearest {
        target = (enemy.x, enemy.y)
        nearest = d
      }
    }
    target
  } else {
    w.journey.beacon()
  }
  let bearing = @math.atan2(x - w.player.x, w.player.y - z) + self.camera.yaw
  Some({
    step,
    total,
    title,
    objective,
    bearing,
    can_dodge: w.journey.can_dodge(),
    can_bind: w.journey.can_bind(),
  })
}

///|
/// Stone lanterns replace trees on the solid tiles flanking each passage.
fn road_lantern(
  parts : Array[@procedural3d.RigidGeometry],
  x : Double,
  z : Double,
  gate : Bool,
) -> Unit {
  let h = if gate { 2.65 } else { 1.15 }
  parts[6].loft(
    x,
    z,
    [
      (0.0, 0.54, 0.54),
      (0.18, 0.54, 0.54),
      (0.33, 0.32, 0.32),
      (h, 0.25, 0.25),
      (h + 0.1, 0.44, 0.44),
    ],
    8,
    0,
  )
  parts[17].loft(
    x,
    z,
    [(h + 0.1, 0.44, 0.44), (h + 0.18, 0.45, 0.45), (h + 0.22, 0.22, 0.22)],
    8,
    0,
  )
  parts[8].loft(
    x,
    z,
    [(h + 0.22, 0.19, 0.19), (h + 0.46, 0.22, 0.22), (h + 0.63, 0.14, 0.14)],
    6,
    0,
  )
  parts[17].loft(
    x,
    z,
    [
      (h + 0.63, 0.42, 0.42),
      (h + 0.69, 0.4, 0.4),
      (h + 0.92, 0.07, 0.07),
      (h + 1.09, 0.01, 0.01),
    ],
    8,
    0,
  )
}
