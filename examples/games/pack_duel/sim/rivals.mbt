///|
pub(all) struct Rival {
  /// Key for the view's name, picture and advice.
  id : String
  hp : Int32
  bag : Bag
}

///|
/// A rival whose tools are (kind, level, x, y, turn).
fn rival(
  id : String,
  hp : Int32,
  tools : Array[(Kind, Int32, Int32, Int32, Int32)],
) -> Rival {
  {
    id,
    hp,
    bag: {
      columns: max_columns,
      rows: max_rows,
      pieces: tools.mapi((index, tool) => {
        id: index,
        kind: tool.0,
        level: tool.1,
        x: tool.2,
        y: tool.3,
        turn: tool.4,
        fresh: false,
      }),
    },
  }
}

///|
/// Two rivals for each step of the ladder but the first. Each asks for a
/// different answer, and carries one tool worth bracing for.
pub fn rivals() -> Array[Array[Rival]] {
  [
    [
      rival("novice", 70, [
        (Dagger, 1, 1, 1, 0),
        (Buckler, 1, 2, 1, 0),
        (Hammer, 1, 3, 2, 0),
      ]),
    ],
    [
      rival("woodcutter", 180, [
        (Axe, 1, 1, 1, 0),
        (Whetstone, 1, 2, 2, 0),
        (Apple, 1, 0, 1, 0),
        (Dagger, 1, 0, 2, 0),
        (Hammer, 1, 3, 1, 0),
      ]),
      rival("thief", 165, [
        (Dagger, 1, 1, 1, 0),
        (Whetstone, 1, 2, 1, 0),
        (Dagger, 1, 3, 1, 0),
        (Dagger, 1, 2, 2, 0),
        (Chain, 1, 4, 0, 0),
      ]),
    ],
    [
      rival("gatekeeper", 230, [
        (Buckler, 1, 0, 1, 0),
        (Plate, 1, 1, 1, 0),
        (Buckler, 1, 1, 2, 0),
        (Sword, 2, 2, 1, 0),
        (Dagger, 2, 2, 0, 0),
        (Hammer, 1, 3, 1, 0),
      ]),
      rival("cook", 290, [
        (Apple, 2, 0, 1, 0),
        (Apple, 1, 1, 1, 0),
        (Sword, 2, 2, 1, 0),
        (Whetstone, 1, 2, 0, 0),
        (Sword, 1, 3, 1, 0),
        (Cauldron, 1, 0, 2, 0),
      ]),
    ],
    [
      rival("clockmaker", 380, [
        (Axe, 1, 0, 0, 0),
        (Hourglass, 1, 1, 1, 0),
        (Axe, 1, 1, 2, 0),
        (Buckler, 2, 2, 1, 0),
        (Hammer, 1, 3, 1, 0),
      ]),
      rival("cutpurse", 340, [
        (Dagger, 1, 1, 0, 0),
        (Dagger, 1, 0, 1, 0),
        (Whetstone, 1, 1, 1, 0),
        (Dagger, 1, 2, 1, 0),
        (Dagger, 1, 1, 2, 0),
        (Dagger, 1, 2, 0, 0),
        (Buckler, 1, 2, 2, 0),
        (Chain, 1, 4, 0, 0),
      ]),
    ],
    [
      rival("poisoner", 520, [
        (Dagger, 2, 0, 1, 0),
        (Vial, 1, 1, 1, 0),
        (Dagger, 2, 2, 1, 0),
        (Dagger, 2, 1, 0, 0),
        (Apple, 2, 1, 2, 0),
        (Cauldron, 2, 3, 1, 0),
      ]),
      rival("lancer", 500, [
        (Spear, 2, 0, 0, 0),
        (Whetstone, 1, 1, 1, 0),
        (Spear, 2, 2, 0, 0),
        (Buckler, 2, 1, 2, 0),
        (Hammer, 2, 3, 1, 0),
      ]),
    ],
    [
      rival("bannerman", 500, [
        (Sword, 2, 0, 1, 0),
        (Flag, 1, 1, 1, 0),
        (Sword, 2, 2, 1, 0),
        (Sword, 2, 1, 0, 1),
        (Buckler, 2, 0, 3, 0),
        (Chain, 2, 4, 0, 0),
      ]),
      rival("turtle", 480, [
        (Tower, 1, 0, 0, 0),
        (Spikes, 2, 1, 0, 0),
        (Tower, 1, 2, 0, 0),
        (Sword, 3, 1, 1, 0),
        (Buckler, 2, 0, 2, 0),
        (Hammer, 3, 3, 1, 0),
      ]),
    ],
    [
      rival("knight", 580, [
        (Mail, 2, 0, 0, 0),
        (Sword, 3, 1, 0, 0),
        (Whetstone, 2, 2, 1, 0),
        (Sword, 3, 2, 2, 1),
        (Tower, 1, 0, 2, 0),
        (Hammer, 3, 3, 0, 0),
      ]),
      rival("witch", 680, [
        (Cauldron, 2, 0, 0, 0),
        (Apple, 2, 2, 0, 0),
        (Dagger, 2, 1, 2, 0),
        (Vial, 2, 2, 2, 0),
        (Dagger, 2, 2, 1, 0),
        (Dagger, 2, 3, 2, 0),
        (Dagger, 1, 2, 3, 0),
        (Cauldron, 2, 3, 0, 0),
      ]),
    ],
    [
      rival("captain", 680, [
        (Sword, 2, 0, 0, 0),
        (Flag, 1, 1, 0, 0),
        (Sword, 3, 2, 0, 0),
        (Spear, 2, 0, 2, 1),
        (Buckler, 2, 0, 3, 0),
        (Plate, 1, 1, 3, 0),
        (Buckler, 2, 2, 3, 0),
        (Hammer, 3, 3, 0, 0),
        (Hourglass, 1, 3, 2, 0),
      ]),
      rival("queen", 640, [
        (Axe, 2, 0, 0, 0),
        (Hourglass, 1, 1, 1, 0),
        (Axe, 2, 1, 2, 0),
        (Vial, 1, 0, 2, 0),
        (Mail, 1, 3, 1, 1),
        (Buckler, 1, 2, 1, 0),
        (Apple, 2, 0, 3, 0),
        (Hammer, 3, 3, 2, 0),
        (Chain, 1, 2, 0, 1),
      ]),
    ],
  ]
}
