///|
fn pieces_json(pieces : Array[Piece]) -> Json {
  Json::array(
    pieces.map(piece => {
      let value : Json = {
        "id": piece.id,
        "kind": piece.kind.id(),
        "level": piece.level,
        "x": piece.x,
        "y": piece.y,
        "turn": piece.turn,
      }
      value
    }),
  )
}

///|
pub fn Run::snapshot(self : Run) -> Json {
  {
    "phase": match self.phase {
      Shopping => "shopping"
      Fighting => "fighting"
      Settled => "settled"
      Champion => "champion"
      Beaten => "beaten"
    },
    "round": self.round,
    "wins": self.wins,
    "losses": self.losses,
    "gold": self.gold,
    "rival": self.rival().id,
    "columns": self.bag.columns,
    "rows": self.bag.rows,
    "bag": pieces_json(self.bag.pieces),
    "shelf": pieces_json(self.shelf.filter_map(slot => slot)),
    "offers": Json::array(
      self.offers.map(offer => {
        Json::string(if offer.sold { "sold" } else { offer.kind.id() })
      }),
    ),
    "duel": match self.duel {
      Some(duel) =>
        {
          "clock": duel.clock,
          "hp": duel.mine.hp,
          "shield": duel.mine.shield,
          "braces": duel.mine.braces,
          "parried": duel.mine.parried,
          "smashed": duel.mine.smashed,
          "rival_hp": duel.theirs.hp,
          "threat": match duel.threat() {
            Some((left, _)) => left
            None => -1
          },
        }
      None => Json::null()
    },
  }
}
