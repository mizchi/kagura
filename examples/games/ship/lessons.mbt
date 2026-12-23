///|
/// A new rule, shown once before the battle that needs it.
priv struct Lesson {
  title : String
  steps : Array[@kit.Step]
}

///|
fn lesson(column : Int32) -> Lesson? {
  fn step(icon : (Int32, Int32), color : Int32, text : String) -> @kit.Step {
    { icon, color, text, }
  }

  let shield = @sim.shield_column
  let crew = @sim.crew_column
  let power = @sim.power_column
  let raid = @sim.raid_column
  if column == shield {
    Some({
      title: "水の盾とそろえ撃ち",
      steps: [
        step(
          part_icon(Shield),
          @kit.sky,
          "水の盾は、1枚が弾を1発止め、しばらくすると戻ります。敵にも、こちらの船にもあります。",
        ),
        step(
          gun_icon(Twin),
          gun_color(Twin),
          "1発ずつ撃つと、毎回止められます。2門の装填がそろってから一斉に撃つと、残りの弾が当たります。",
        ),
      ],
    })
  } else if column == crew {
    Some({
      title: "乗員を動かす",
      steps: [
        step(
          (28, 11),
          @kit.orange,
          "敵が火の弾を撃ってきます。火は部屋を壊し、大きくなると隣へ移ります。",
        ),
        step(
          role_icon(Fitter),
          role_color(Fitter),
          "乗員をクリックしてから部屋をクリックすると、その部屋へ行きます。着くと、消火と修理を自分で始めます。",
        ),
        step(
          part_icon(Sickbay),
          @kit.good,
          "何もない時は、砲室・盾室・機関室にいると、その部屋の働きが良くなります。",
        ),
      ],
    })
  } else if column == power {
    Some({
      title: "動力を振り分ける",
      steps: [
        step(
          part_icon(Engine),
          @kit.gold,
          "左下の「+」「-」で動力を動かせます。盾は枚数、機関はよけやすさ、修理は乗員の仕事の早さが上がります。",
        ),
        step(
          (31, 11),
          @kit.sky,
          "この敵の弾は船に穴をあけます。水が半分をこえた部屋は止まります。乗員を送って穴をふさぎます。",
        ),
        step(
          (17, 8),
          @kit.ink,
          "機関に動力があると「逃げる」がたまります。危ない時は、品をあきらめて次の区画へ進めます。",
        ),
      ],
    })
  } else if column == raid {
    Some({
      title: "乗りこんでくる敵",
      steps: [
        step(
          raider_icon, @kit.bad, "小舟で2人ずつ乗りこんできます。盾では止まりません。放っておくと、部屋を次々に壊します。",
        ),
        step(
          role_icon(Deckhand),
          role_color(Deckhand),
          "1人では、たいてい負けます。同じ部屋へ2人以上を送ってください。水夫がいちばん強い人です。",
        ),
      ],
    })
  } else if column == @sim.columns - 1 {
    Some({
      title: "港の入口の大船",
      steps: [
        step(
          (38, 11),
          @kit.bad,
          "盾が3枚あります。盾室を壊すか、「盾くずし」や「もり砲」を使うと、弾が通ります。",
        ),
        step(
          (45, 9),
          @kit.violet,
          "魚雷は盾の下を通り、船体を3減らします。狙われたら、機関へ動力を移してよけます。",
        ),
        step(
          raider_icon, @kit.orange, "船体が半分になると、敵が乗りこんできます。乗員を固めておきましょう。",
        ),
      ],
    })
  } else {
    None
  }
}
