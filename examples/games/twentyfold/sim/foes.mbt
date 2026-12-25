///|
/// Monsters met together. `core` is always there; `more` join in this order as
/// the party goes deeper.
priv struct Band {
  name : String
  words : String
  core : Array[Int32]
  more : Array[Int32]
}

///|
/// A battle that waits, ready to be shown before it is fought.
#derive(Debug, ToJson, FromJson)
pub struct Encounter {
  name : String
  words : String
  place : Place
  posts : Array[Post]
  health : Int32
  damage : Int32
}

///|
pub fn Encounter::force(self : Encounter) -> Force {
  { posts: self.posts, relics: [], health: self.health, damage: self.damage, }
}

///|
fn bands(floor : Int32, place : Place) -> Array[Band] {
  match (floor, place) {
    (0, Fight) =>
      [
        {
          name: "坑道のゴブリン",
          words: "隣り合って殴ってくる。先に数を減らしたい",
          core: [goblin, goblin, goblin_archer],
          more: [goblin, hobgoblin, goblin_archer, shaman],
        },
        {
          name: "ネズミの巣",
          words: "一匹ずつは弱いが、数が多い",
          core: [rat, rat, rat, rat],
          more: [slime, rat, rat, slime],
        },
        {
          name: "灰色狼の群れ",
          words: "後ろの仲間へ跳びかかってくる",
          core: [wolf, wolf, goblin],
          more: [goblin_archer, wolf, hobgoblin, wolf],
        },
        {
          name: "ぬめる広間",
          words: "スライムは傷がふさがる前に倒したい",
          core: [slime, goblin_archer, rat],
          more: [goblin_archer, slime, rat, goblin],
        },
      ]
    (0, Elite) =>
      [
        {
          name: "寝ぼけオーガ",
          words: "動きは遅いが、一撃が重い",
          core: [ogre, goblin, goblin_archer],
          more: [shaman, goblin],
        },
        {
          name: "呪い師の宴",
          words: "呪い師が仲間を呼びつづける",
          core: [shaman, hobgoblin, goblin_archer, goblin],
          more: [hobgoblin, shaman],
        },
        {
          name: "人食い宝箱",
          words: "宝箱のふりをしていた。飲みこまれると動けない",
          core: [mimic, rat, rat],
          more: [rat, rat],
        },
      ]
    (0, _) =>
      [
        {
          name: "ゴブリン王",
          words: "玉座車から号令をかけ、子分を呼びつづける",
          core: [goblin_king, hobgoblin, goblin, goblin_archer, goblin_archer],
          more: [],
        },
      ]
    (1, Fight) =>
      [
        {
          name: "骨の隊列",
          words: "骸骨は1度だけ起き上がる",
          core: [skeleton, skeleton, skeleton, bone_archer],
          more: [bone_archer, skeleton, zombie, bone_archer],
        },
        {
          name: "さまよう灯",
          words: "亡霊への攻撃は不利になる。呪文が頼り",
          core: [ghost, ghost, zombie, bone_archer],
          more: [ghost, skeleton, bone_archer, zombie],
        },
        {
          name: "腹ぺこの影",
          words: "屍鬼とクモが後ろへ回りこむ",
          core: [ghoul, ghoul, zombie, spider],
          more: [bone_archer, ghoul, zombie, spider],
        },
        {
          name: "糸の回廊",
          words: "糸にからまると動けない",
          core: [spider, spider, skeleton, ghost],
          more: [spider, bone_archer, skeleton, ghost],
        },
      ]
    (1, Elite) =>
      [
        {
          name: "燭台の死霊術師",
          words: "倒しても骸骨が増える。術師を急いで倒したい",
          core: [necromancer, skeleton, skeleton, zombie, bone_archer],
          more: [necromancer, zombie],
        },
        {
          name: "目覚めた彫像",
          words: "ガーゴイルのACは17。当てる工夫がいる",
          core: [gargoyle, gargoyle, bone_archer, bone_archer],
          more: [ghost, gargoyle],
        },
      ]
    (1, _) =>
      [
        {
          name: "沈んだ墓所の賢者",
          words: "朗読が隊の全員に届く。1度だけ起き上がる",
          core: [lich, gargoyle, skeleton, skeleton, bone_archer, ghost],
          more: [],
        },
      ]
    (_, Fight) =>
      [
        {
          name: "炉のしもべ",
          words: "固まっているとまとめて焼かれる",
          core: [salamander, salamander, cultist, cultist, bonfire],
          more: [cultist, salamander, drake, cultist],
        },
        {
          name: "台所の盗人",
          words: "小悪魔は後ろへ回りこみ、命を吸う",
          core: [imp, imp, imp, bonfire, cultist],
          more: [imp, bonfire, salamander, imp],
        },
        {
          name: "燃える薪",
          words: "近くで殴ると火傷する。遠くから戦いたい",
          core: [bonfire, bonfire, bonfire, cultist, cultist],
          more: [salamander, bonfire, cultist, drake],
        },
        {
          name: "橋の下の大岩",
          words: "トロールは傷がふさがる。一気に倒したい",
          core: [troll, salamander, cultist, imp],
          more: [cultist, imp, troll, salamander],
        },
      ]
    (_, Elite) =>
      [
        {
          name: "鈴のミノタウロス",
          words: "いちばん後ろの仲間へ突っこんでくる",
          core: [minotaur, minotaur, cultist, cultist, salamander],
          more: [minotaur, cultist],
        },
        {
          name: "首なし黒騎士",
          words: "ACは18。1度だけ起き上がる",
          core: [black_knight, drake, cultist, cultist, imp],
          more: [black_knight, salamander],
        },
      ]
    _ =>
      [
        {
          name: "炉の赤竜",
          words: "息吹は狙われた者の列をまるごと焼く。一列に並ばないこと",
          core: [red_dragon, drake, salamander, cultist, cultist, bonfire],
          more: [],
        },
      ]
  }
}

///|
/// Percent added to monsters' hit points and damage on each difficulty.
let toughness : Array[(Int32, Int32)] = [
  (-24, -16),
  (0, 0),
  (15, 8),
  (30, 16),
  (45, 26),
]

///|
pub let difficulty_names : Array[String] = [
  "見習い", "冒険者", "勇者", "英雄", "伝説",
]

///|
/// Hit points and damage in percent for a depth of 0 to 23.
fn growth(floor : Int32, row : Int32) -> (Int32, Int32) {
  match floor {
    0 => (row * 4 - 10, row * 3 - 12)
    1 => (row * 5 + 61, row * 3 + 15)
    _ => (row * 7 + 133, row * 3 + 46)
  }
}

///|
/// Who waits at a place on the map.
fn encounter(
  rng : @random.Rng,
  floor : Int32,
  row : Int32,
  place : Place,
  difficulty : Int32,
  avoid : String,
) -> Encounter {
  let choices = bands(floor, place).filter(band => band.name != avoid)
  let band = rng.pick(choices)
  let extra = match place {
    Fight => (row + 1) / 2
    Elite => (row - 2) / 2
    _ => 0
  }
  let kinds = [..band.core, ..band.more.iter().take(extra)]
  let (health, damage) = growth(floor, row)
  let (tough, sharp) = toughness[difficulty]
  // The first monster of the harder bands leads them.
  let veterans = match (floor, place) {
    (0, Fight) => if row >= 5 { 1 } else { 0 }
    (1, Fight) => row / 3
    (_, Fight) => 1 + row / 2
    (0, _) => 0
    (1, _) => 1
    _ => 2
  }
  let mut promoted = 0
  let posts : Array[Post] = []
  let taken : Array[Int32] = []
  for kind in kinds {
    let nature = roster[kind]
    let stars = if promoted < veterans && !nature.quirks.contains(Boss) {
      promoted += 1
      2
    } else {
      1
    }
    let cell = seat_for(rng, nature, taken)
    taken.push(cell)
    posts.push({ kind, stars, cell, items: [], })
  }
  {
    name: band.name,
    words: band.words,
    place,
    posts,
    health: (100 + health) * (100 + tough) / 100 - 100,
    damage: (100 + damage) * (100 + sharp) / 100 - 100,
  }
}

///|
/// Melee in front, archers behind, from the middle rows outward.
fn seat_for(rng : @random.Rng, nature : Kind, taken : Array[Int32]) -> Int32 {
  let wanted = if nature.quirks.contains(Boss) {
    [5, 6, 4, 7]
  } else if nature.range >= 3 {
    [7, 6, 5, 4]
  } else {
    [4, 5, 6, 7]
  }
  for column in wanted {
    let open = [2, 1, 3, 0, 4]
      .map(row => cell_at(column, row))
      .filter(cell => !taken.contains(cell))
    // Leave gaps in a column, so the line is not a wall.
    if open.length() > 1 {
      return if nature.quirks.contains(Boss) {
        open[0]
      } else {
        open[rng.below(open.length().min(3))]
      }
    }
  }
  for cell in 0..<cells {
    if place_of(cell).0 >= half && !taken.contains(cell) {
      return cell
    }
  }
  cells - 1
}

///|
/// One of the battles of a floor, for looking at all of them.
pub fn sample_encounter(
  seed : Int32,
  floor : Int32,
  place : Place,
) -> Encounter {
  encounter(@random.Rng::new(seed), floor, seed % (depth - 1), place, 1, "")
}
