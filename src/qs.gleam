pub type GameResult {
  GameResult(
    standings: List(#(String, Int, List(Chip))),
    winner_points: Int,
    winner_seat: Int,
    winner_strategy: String,
  )
}

pub type BonusDie {
  BonusVP(value: Int)
  BonusRuby
  BonusDroplet
  BonusPumpkin
}

pub type RubyAction {
  MoveDroplet
  RefillFlask
}

// Using Set 1 only to start, maybe extend to others later
// Note: Toadstools that are advanced by pumpkins have an updated Value
// e.g. a Toadstool(2) placed after a pumpkin becomes a Toadstool(3) in the pot
// This doesn't affect the chip in the player's list of ingredients.
pub type Chip {
  CherryBomb(value: Int)
  Pumpkin
  CrowSkull(value: Int)
  Toadstool(value: Int)
  Mandrake(value: Int)
  Hawkmoth
  GardenSpider(value: Int)
  GhostBreath
}

pub fn available_chip_costs(turn: Int) -> List(#(Chip, Int)) {
  // Invariant: returns all available chips in ascending order of coin cost
  case turn {
    1 -> chips_turn1
    2 -> chips_turn2
    _ -> chips_all
  }
}

const chips_turn1 = [
  #(Pumpkin, 3),
  #(GardenSpider(1), 4),
  #(CrowSkull(1), 5),
  #(Toadstool(1), 6),
  #(GardenSpider(2), 8),
  #(CrowSkull(2), 10),
  #(Toadstool(2), 10),
  #(Hawkmoth, 10),
  #(GardenSpider(4), 14),
  #(Toadstool(4), 16),
  #(CrowSkull(4), 19),
]

const chips_turn2 = [
  #(Pumpkin, 3),
  #(GardenSpider(1), 4),
  #(CrowSkull(1), 5),
  #(Toadstool(1), 6),
  #(GardenSpider(2), 8),
  #(Mandrake(1), 8),
  #(CrowSkull(2), 10),
  #(Toadstool(2), 10),
  #(Hawkmoth, 10),
  #(Mandrake(2), 12),
  #(GardenSpider(4), 14),
  #(Toadstool(4), 16),
  #(Mandrake(4), 18),
  #(CrowSkull(4), 19),
]

const chips_all = [
  #(Pumpkin, 3),
  #(GardenSpider(1), 4),
  #(CrowSkull(1), 5),
  #(Toadstool(1), 6),
  #(GardenSpider(2), 8),
  #(Mandrake(1), 8),
  #(GhostBreath, 9),
  #(CrowSkull(2), 10),
  #(Toadstool(2), 10),
  #(Hawkmoth, 10),
  #(Mandrake(2), 12),
  #(GardenSpider(4), 14),
  #(Toadstool(4), 16),
  #(Mandrake(4), 18),
  #(CrowSkull(4), 19),
]
