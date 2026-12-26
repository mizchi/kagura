///|
/// A part of the game and who plays it: an entry of `cast` in the character
/// list. The game and its scenes know the part by its name and size, so another
/// model can take it over without a change to them.
pub(all) struct Role {
  name : String
  /// `None` while there is no model: a block of this size stands there.
  character : AvatarSpec?
  height : Double
  width : Double
  depth : Double
  /// Paints a stand-in, to tell the parts apart. A finished model keeps its own
  /// colours.
  color : @math3d.Vec4
}

///|
/// The parts in the order of the list; none when it has no `cast`.
pub fn parse_cast(source : String) -> Array[Role] raise AvatarError {
  let (characters, root) = read_character_list(source)
  guard root is { "cast": cast, .. } else { return [] }
  guard cast is Object(parts) else {
    raise AvatarError("cast needs an entry with a name for each part")
  }
  let roles : Array[Role] = []
  for name, part in parts {
    let character = match part {
      { "character": String(id), .. } => {
        let found = characters.iter().find_first(spec => spec.id == id)
        if found is None {
          raise AvatarError("\{name}: the list has no character \{id}")
        }
        found
      }
      _ => None
    }
    let height = match (size(name, part, "height"), character) {
      (Some(height), _) => height
      (None, Some(spec)) => spec.height
      _ =>
        raise AvatarError("\{name}: a part without a character needs a height")
    }
    let width = size(name, part, "width").unwrap_or(height * 0.35)
    let color = match part {
      { "color": String(text), .. } =>
        match parse_color(text) {
          Some(color) => color
          None => raise AvatarError("\{name}: a color is written as #ff8040")
        }
      _ => @math3d.Vec4::new(0.7, 0.7, 0.7, 1.0)
    }
    roles.push({
      name,
      character,
      height,
      width,
      depth: size(name, part, "depth").unwrap_or(width),
      color,
    })
  }
  roles
}

///|
fn size(
  name : String,
  part : Json,
  field : String,
) -> Double? raise AvatarError {
  guard part is Object(fields) && fields.get(field) is Some(value) else {
    return None
  }
  guard value is Number(size, ..) && size > 0.0 else {
    raise AvatarError("\{name}: \{field} must be a positive number")
  }
  Some(size)
}

///|
fn parse_color(text : String) -> @math3d.Vec4? {
  guard text.length() == 7 && text.has_prefix("#") else { return None }
  let mut value = 0
  for letter in text[1:] {
    let digit = match letter {
      '0'..<='9' => letter.to_int() - '0'
      'a'..<='f' => letter.to_int() - 'a' + 10
      'A'..<='F' => letter.to_int() - 'A' + 10
      _ => return None
    }
    value = value * 16 + digit
  }
  let channel = (shift : Int32) => ((value >> shift) & 255).to_double() / 255.0
  Some(@math3d.Vec4::new(channel(16), channel(8), channel(0), 1.0))
}

///|
/// The body of a part before its model is there, or in place of it.
pub fn Role::block(self : Role) -> Avatar raise AvatarError {
  Avatar::block(
    height=self.height,
    width=self.width,
    depth=self.depth,
    color=self.color,
  )
}

///|
/// The model of the part's character, in the size the part has.
pub fn Role::dress(self : Role, model : Avatar) -> Avatar {
  if model.is_stand_in() {
    model.variant(height=self.height, color=self.color)
  } else {
    model.variant(height=self.height)
  }
}

///|
/// A character without a model: a block of this size with a mark where its face
/// is. It moves, turns and is drawn like any other, but has no motions.
pub fn Avatar::block(
  height~ : Double,
  width~ : Double = height * 0.35,
  depth~ : Double = width,
  color~ : @math3d.Vec4 = @math3d.Vec4::new(0.7, 0.7, 0.7, 1.0),
) -> Avatar raise AvatarError {
  guard height > 0.0 && width > 0.0 && depth > 0.0 else {
    raise AvatarError("a block needs a height, a width and a depth")
  }
  // The mark sticks out in front, and is part of the depth.
  let nose = depth * 0.15
  let body = @mesh3d.Mesh3D::box(width, height, depth - nose)
  let mark = @mesh3d.Mesh3D::box(width * 0.5, height * 0.08, nose)
  let vertices : Array[Double] = []
  // Standing on the origin, so that its node in the game is where it stands.
  for
    piece in [
      (body, 0.0, -nose / 2.0),
      (mark, height * 0.81, (depth - nose) / 2.0),
    ] {
    let (mesh, up, ahead) = piece
    for i, value in mesh.vertex_data {
      vertices.push(
        match i % 8 {
          1 => value + up
          2 => value + ahead
          _ => value
        },
      )
    }
  }
  let first = body.vertex_count()
  let indices = [..body.indices, ..mark.indices.map(index => index + first)]
  let count = first + mark.vertex_count()
  let bone : @skeleton3d.Bone = {
    name: "Block",
    parent: -1,
    local_transform: @transform3d.Transform3D::from_position(
      @math3d.Vec3::zero(),
    ),
  }
  Avatar::new(
    @skeleton3d.Skeleton::new([bone], [@math3d.Mat4::identity()]),
    [
      {
        asset: @scene3d.SkinnedMeshAsset::new(
          @mesh3d.Mesh3D::new(vertices, indices),
          {
            vertex_count: count,
            joint_indices: Array::make(count * 4, 0),
            weights: Array::makei(count * 4, i => {
              if i % 4 == 0 {
                1.0
              } else {
                0.0
              }
            }),
          },
        ),
        material: @scene3d.Material::new(color~),
      },
    ],
    Map([]),
    height~,
    stand_in=true,
  )
}
