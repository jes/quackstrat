pub type GameResult {
  GameResult // TODO
}

pub type BonusDie {
  BonusVP(value: Int)
  BonusRuby
  BonusDroplet
  BonusPumpkin
}

// Using Set 1 only to start, maybe extend to others later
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
