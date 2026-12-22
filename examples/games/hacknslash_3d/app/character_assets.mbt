// Shared immutable modular assets. Heads reuse the same species sculpt as enemies.

///|
let character_source_parts : Array[CharacterPart] = build_hunter_parts()

///|
let character_slot_assets : Map[Int32, Array[CharacterPart]] = Map::new()

///|
let character_heads : Array[Array[CharacterPart]] = [
  Human,
  Goblin,
  Kobold,
  Skeleton,
].map(build_character_head)

///|
fn character_head_parts(species : CharacterSpecies) -> Array[CharacterPart] {
  character_heads[species.index()]
}

///|
fn build_character_head(species : CharacterSpecies) -> Array[CharacterPart] {
  let parts : Array[CharacterPart] = []
  if species == Human {
    for part in character_source_parts {
      if part.name != "cloth" && part.name != "shadow" && part.name != "eyes" {
        continue
      }
      let data = @procedural3d.RigidGeometry::new()
      data.append_joint(part.mesh, part.skin, 5, 5)
      let mesh = data.build_mesh()
      let skin = data.build_skin()
      parts.push({
        name: "head_" + part.name,
        mesh,
        skin,
        packed: @skeleton3d.build_skinned_vertex_data(mesh, skin),
        color: part.color,
      })
    }
  } else {
    let monster = build_monster_mesh_data(
      match species {
        Goblin => @game.Goblin
        Kobold => @game.Kobold
        _ => @game.Skeleton
      },
    )
    for part in monster.parts {
      let data = @procedural3d.RigidGeometry::new()
      data.append_joint(part.geometry.bind_mesh, part.geometry.skin_data, 2, 5)
      if data.indices.is_empty() {
        continue
      }
      // Align species faces with the hunter neck instead of the enemy socket.
      for i = 1; i < data.vertices.length(); i = i + 8 {
        data.vertices[i] += 0.59
      }
      let mesh = data.build_mesh()
      let skin = data.build_skin()
      parts.push(
        right_handed_hunter_part({
          name: "head_" + part.name,
          mesh,
          skin,
          packed: @skeleton3d.build_skinned_vertex_data(mesh, skin),
          color: part.color,
        }),
      )
    }
  }
  parts
}

///|
let character_base_parts : Array[CharacterPart] = {
  let body = @procedural3d.RigidGeometry::new()
  let v = @math3d.Vec3::new
  body.loft(
    0.0,
    0.0,
    [
      (0.713, 0.174, 0.112),
      (0.947, 0.141, 0.104),
      (1.174, 0.197, 0.133),
      (1.226, 0.193, 0.113),
      (1.29, 0.078, 0.079),
      (1.364, 0.074, 0.073),
    ],
    10,
    1,
  )
  for side in [-1.0, 1.0] {
    let left = side < 0.0
    let arm = if left { 6 } else { 2 }
    let leg = if left { 8 } else { 10 }
    let x = side * 0.115
    body.segment(
      v(side * 0.194, 1.195, 0.0),
      v(side * 0.256, 1.188, 0.0),
      0.081,
      0.078,
      7,
      arm,
    )
    body.segment(
      v(side * 0.24, 1.225, 0.0),
      v(side * 0.30, 0.91, 0.02),
      0.078,
      0.055,
      7,
      arm,
    )
    body.segment(
      v(side * 0.30, 0.967, 0.02),
      v(side * 0.322, 0.707, 0.079),
      0.062,
      0.039,
      7,
      arm + 1,
    )
    body.loft(
      side * 0.322,
      0.08,
      [(0.626, 0.039, 0.053), (0.681, 0.058, 0.062), (0.73, 0.044, 0.043)],
      7,
      arm + 1,
    )
    body.loft(
      x,
      0.0,
      [(0.368, 0.072, 0.074), (0.605, 0.104, 0.113), (0.788, 0.103, 0.109)],
      8,
      leg,
    )
    body.loft(
      x,
      0.0,
      [(0.055, 0.061, 0.056), (0.273, 0.076, 0.079), (0.432, 0.067, 0.071)],
      8,
      leg + 1,
    )
    body.loft(
      x,
      0.044,
      [(0.0, 0.077, 0.136), (0.052, 0.079, 0.134), (0.101, 0.061, 0.073)],
      8,
      leg + 1,
    )
  }
  [finish_hunter_part(body, "body_underclothes", 0x282333)]
}

///|
fn character_outfit_parts(
  species : CharacterSpecies,
  outfit : CharacterOutfit,
) -> Array[CharacterPart] {
  let parts = character_base_parts.copy()
  parts.append(character_head_parts(species))
  for slot in @game.equipment_slots() {
    if slot == @game.Weapon {
      continue
    }
    if outfit.style(slot) is Some(style) {
      parts.append(character_gear_parts(slot, style))
    }
  }
  parts
}

///|
fn gear_palette(style : GearStyle) -> (Int32, Int32, Int32) {
  match style {
    Worn => (0x35414A, 0xB29462, 0x91BDC5)
    Leather => (0x674437, 0xC19C65, 0xD19B58)
    Plate => (0x526778, 0xD4C5A7, 0x6ED5FA)
    Occult => (0x38284E, 0xBC9670, 0xC688FF)
  }
}

///|
fn character_gear_parts(
  slot : @game.EquipSlot,
  style : GearStyle,
) -> Array[CharacterPart] {
  let key = slot.index() * 4 + style.index()
  match character_slot_assets.get(key) {
    Some(parts) => parts
    None => {
      let parts = build_character_gear(slot, style)
      character_slot_assets[key] = parts
      parts
    }
  }
}

///|
fn build_character_gear(
  slot : @game.EquipSlot,
  style : GearStyle,
) -> Array[CharacterPart] {
  let parts : Array[CharacterPart] = []
  let prefix = "slot" + slot.index().to_string() + "_"
  let (main_color, trim_color, gem_color) = gear_palette(style)
  let joints = match slot {
    @game.Armor => [1, 2, 6, 12, 13]
    @game.Helmet => if style == Worn { [5] } else { [] }
    @game.Gloves => [3, 7]
    @game.Boots => [9, 11]
    _ => []
  }
  for part in character_source_parts {
    if part.name == "shadow" ||
      part.name == "eyes" ||
      (slot == @game.Helmet && part.name == "cloth") {
      continue
    }
    let data = @procedural3d.RigidGeometry::new()
    for joint in joints {
      data.append_joint(part.mesh, part.skin, joint, joint)
    }
    if data.indices.is_empty() {
      continue
    }
    let mesh = data.build_mesh()
    let skin = data.build_skin()
    let color = if style == Worn ||
      part.name == "leather" ||
      part.name == "coat" {
      part.color
    } else {
      hex_to_vec4(
        if part.name == "brass" || part.name == "cloth" {
          trim_color
        } else {
          main_color
        },
      )
    }
    parts.push({
      name: prefix + part.name,
      mesh,
      skin,
      color,
      packed: @skeleton3d.build_skinned_vertex_data(mesh, skin),
    })
  }
  let shell = @procedural3d.RigidGeometry::new()
  let trim = @procedural3d.RigidGeometry::new()
  let gem = @procedural3d.RigidGeometry::new()
  let v = @math3d.Vec3::new
  match slot {
    @game.Helmet =>
      if style != Worn {
        // The swept hood, fluted helm and crooked mitre leave the jaw free.
        match style {
          Leather => {
            shell.loft(
              0.0,
              -0.012,
              [
                (1.29, 0.201, 0.159),
                (1.48, 0.16, 0.137),
                (1.6, 0.147, 0.162),
                (1.699, 0.036, 0.07),
              ],
              10,
              5,
            )
            for s in [-1.0, 1.0] {
              let a = v(0.0, 1.525, 0.224)
              let b = v(s * 0.138, 1.46, 0.117)
              let c = v(s * 0.18, 1.344, 0.066)
              drape(
                shell,
                5,
                a,
                b,
                v(s * 0.151, 1.605, 0.052),
                v(0.0, 1.699, 0.01),
              )
              drape(
                shell,
                5,
                b,
                c,
                v(s * 0.174, 1.325, -0.119),
                v(s * 0.151, 1.605, 0.052),
              )
              trim.segment(a, b, 0.014, 0.01, 5, 5)
              trim.segment(b, c, 0.01, 0.006, 5, 5)
            }
          }
          Plate => {
            shell.loft(
              0.0,
              0.0,
              [
                (1.486, 0.164, 0.164),
                (1.576, 0.164, 0.173),
                (1.669, 0.104, 0.119),
                (1.71, 0.027, 0.043),
              ],
              10,
              5,
            )
            trim.segment(
              v(0.0, 1.517, 0.178),
              v(0.0, 1.731, -0.013),
              0.02,
              0.033,
              6,
              5,
            )
            for s in [-1.0, 1.0] {
              shell.segment(
                v(s * 0.137, 1.516, 0.047),
                v(s * 0.105, 1.33, 0.1),
                0.055,
                0.039,
                6,
                5,
              )
              trim.segment(
                v(0.0, 1.485, 0.19),
                v(s * 0.153, 1.54, 0.076),
                0.019,
                0.013,
                5,
                5,
              )
              for i in 0..<3 {
                let t = i.to_double()
                spur(
                  trim,
                  5,
                  v(s * 0.146, 1.53 - t * 0.033, 0.009),
                  v(
                    s * (0.282 - t * 0.015),
                    1.792 - t * 0.105,
                    -0.12 - t * 0.06,
                  ),
                  0.044,
                )
              }
            }
            facet(shell, 5, 0.0, 1.396, 0.157, 0.135, 0.051, 0.098, 0.062)
            for x in [-0.052, 0.0, 0.052] {
              facet(
                trim,
                5,
                x,
                1.39,
                0.216 - x.abs() * 0.44,
                0.012,
                0.032,
                0.06,
                0.011,
              )
            }
          }
          _ => {
            shell.loft(
              0.0,
              -0.01,
              [
                (1.488, 0.291, 0.26),
                (1.546, 0.217, 0.187),
                (1.707, 0.118, 0.124),
              ],
              10,
              5,
            )
            shell.segment(
              v(0.0, 1.638, -0.028),
              v(-0.074, 1.831, -0.105),
              0.135,
              0.061,
              8,
              5,
            )
            spur(
              shell,
              5,
              v(-0.074, 1.823, -0.106),
              v(-0.21, 1.876, -0.269),
              0.068,
            )
            trim.loft(
              0.0,
              -0.01,
              [(1.48, 0.299, 0.263), (1.506, 0.287, 0.253)],
              10,
              5,
            )
            for s in [-1.0, 1.0] {
              trim.segment(
                v(0.0, 1.516, 0.215),
                v(s * 0.138, 1.671, 0.031),
                0.019,
                0.011,
                5,
                5,
              )
              spur(
                gem,
                5,
                v(s * 0.207, 1.517, -0.039),
                v(s * 0.269, 1.732, -0.103),
                0.037,
              )
            }
          }
        }
        facet(
          gem,
          5,
          0.0,
          1.538,
          if style == Plate {
            0.193
          } else {
            0.215
          },
          0.036,
          0.073,
          0.045,
          0.021,
        )
      }
    @game.Armor =>
      if style != Worn {
        for side in [-1.0, 1.0] {
          let joint = if side < 0.0 { 6 } else { 2 }
          let x = side * 0.261
          if style == Plate {
            shell.loft(
              x,
              0.0,
              [
                (1.184, 0.171, 0.164),
                (1.263, 0.141, 0.15),
                (1.343, 0.051, 0.104),
              ],
              8,
              joint,
            )
            trim.loft(
              x,
              0.0,
              [(1.181, 0.178, 0.173), (1.209, 0.167, 0.166)],
              8,
              joint,
            )
            facet(
              shell,
              1,
              side * 0.084,
              1.167,
              0.147,
              0.124,
              0.114,
              0.167,
              0.074,
            )
          } else if style == Occult {
            for i in 0..<3 {
              let t = i.to_double()
              spur(
                gem,
                joint,
                v(x, 1.23, 0.09 - t * 0.088),
                v(
                  x + side * (0.148 - t * 0.022),
                  1.365 + 0.065 * t,
                  -0.022 - t * 0.121,
                ),
                0.052,
              )
            }
            drape(
              shell,
              1,
              v(0.0, 1.29, -0.151),
              v(side * 0.236, 1.235, -0.162),
              v(side * 0.373, 0.381, -0.482),
              v(0.0, 0.205, -0.529),
            )
          } else {
            for i in 0..<4 {
              let t = i.to_double()
              spur(
                shell,
                joint,
                v(x, 1.241, 0.091 - t * 0.056),
                v(x + side * 0.174, 1.099 - t * 0.031, -0.059 - t * 0.093),
                0.069,
              )
            }
          }
          trim.segment(
            v(side * 0.157, 1.203, 0.159),
            v(0.0, 1.038, 0.19),
            0.016,
            0.009,
            5,
            1,
          )
          facet(
            gem,
            joint,
            x,
            1.219,
            if style == Plate {
              0.17
            } else {
              0.141
            },
            0.035,
            0.058,
            0.058,
            0.018,
          )
        }
      }
    @game.Gloves =>
      if style != Worn {
        for side in [-1.0, 1.0] {
          let joint = if side < 0.0 { 7 } else { 3 }
          facet(
            shell,
            joint,
            side * 0.32,
            0.837,
            0.135,
            0.084,
            0.113,
            0.085,
            0.022,
          )
          facet(
            gem,
            joint,
            side * 0.32,
            0.837,
            0.153,
            0.031,
            0.046,
            0.046,
            0.017,
          )
        }
      }
    @game.Boots =>
      if style != Worn {
        for side in [-1.0, 1.0] {
          let joint = if side < 0.0 { 9 } else { 11 }
          facet(
            shell,
            joint,
            side * 0.115,
            0.326,
            0.116,
            0.099,
            0.11,
            0.205,
            0.042,
          )
          facet(
            trim,
            joint,
            side * 0.115,
            0.357,
            0.152,
            0.017,
            0.096,
            0.172,
            0.011,
          )
        }
      }
    @game.Offhand => {
      // Stowed on the back, leaving both hands free for bow, focus and flintlock.
      let radius = if style == Plate { 0.31 } else { 0.25 }
      for i in 0..<8 {
        let a = i.to_double() / 8.0 * @math.PI * 2.0
        let b = (i + 1).to_double() / 8.0 * @math.PI * 2.0
        let p = @math3d.Vec3::new(
          @math.sin(a) * radius,
          1.04 + @math.cos(a) * radius,
          -0.28,
        )
        let q = @math3d.Vec3::new(
          @math.sin(b) * radius,
          1.04 + @math.cos(b) * radius,
          -0.28,
        )
        shell.triangle(@math3d.Vec3::new(0.0, 1.04, -0.34), p, q, 1)
        trim.segment(p, q, 0.018, 0.018, 6, 1)
      }
      for s in [-1.0, 1.0] {
        trim.segment(
          v(0.0, 1.04, -0.342),
          v(0.0, 1.04 + s * radius, -0.28),
          0.029,
          0.011,
          5,
          1,
        )
        trim.segment(
          v(0.0, 1.04, -0.342),
          v(s * radius, 1.04, -0.28),
          0.029,
          0.011,
          5,
          1,
        )
      }
      gem.loft(
        0.0,
        -0.365,
        [(0.956, 0.005, 0.005), (1.04, 0.059, 0.036), (1.117, 0.004, 0.004)],
        6,
        1,
      )
    }
    @game.Accessory => {
      trim.loft(
        0.319,
        0.068,
        [(0.702, 0.076, 0.083), (0.737, 0.076, 0.083)],
        8,
        3,
      )
      facet(gem, 3, 0.319, 0.721, 0.149, 0.034, 0.032, 0.032, 0.014)
    }
    @game.Amulet => {
      for side in [-1.0, 1.0] {
        trim.segment(
          @math3d.Vec3::new(side * 0.134, 1.268, 0.133),
          @math3d.Vec3::new(0.0, 1.1, 0.195),
          0.012,
          0.012,
          5,
          1,
        )
      }
      gem.loft(
        0.0,
        0.21,
        [(1.017, 0.003, 0.003), (1.089, 0.045, 0.032), (1.122, 0.005, 0.005)],
        4,
        1,
      )
    }
    _ => ()
  }
  for
    (geometry, name, color) in [
      (shell, "shell", main_color),
      (trim, "trim", trim_color),
      (gem, "gem", gem_color),
    ] {
    if !geometry.indices.is_empty() {
      parts.push(finish_hunter_part(geometry, prefix + name, color))
    }
  }
  parts
}

///|
fn character_weapon_parts(
  weapon : HunterWeaponSet,
  style : GearStyle?,
) -> Array[CharacterPart] {
  match style {
    Some(Leather) | Some(Plate) | Some(Occult) => {
      let (_, color, _) = gear_palette(style.or(Worn))
      weapon.parts.map(part => {
        if part.name == "leather" {
          part
        } else {
          { ..part, color: hex_to_vec4(color), }
        }
      })
    }
    _ => weapon.parts
  }
}
