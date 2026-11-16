import qs

// Places where strategy matters:
// * Do they draw another chip?
// * Do they use flask?
// * If exploded, do they take VP or buy chips?
// * Do they spend rubies to advance droplet or refill flask?
pub type Strategy {
  Strategy(
    title: String,
    // TODO theoretically the player has perfect knowledge of bag contents but not ordering
    // Do we need to take this into account here?
    pick_chip: fn(Int, List(qs.Chip), List(qs.Chip), Int) -> Bool,
    // use_flask: fn() -> Bool,
    // spend_rubies: fn() -> String,
    // exploded_eval_phase: fn() -> String,
    // buy_chips: fn(List(Chip), Int) -> List(Chip),
  )
  // ExplosiveInvestor // Explode early game
  // BalancedBrewer // Max value variety
  // SoupChef // Pumpkins & Toadstools
  // Ornithologist // Maximise Crow Skulls
  // Assassin // Compete for Hawkmoths
  // Gardener // Maximise Mandrakes
  // Jeweller // Spiders & Ghost Breaths
}

// Explosive Investor
// Focus on aggressively drawing chips from the bag.
// * Deliberately bust on rounds 1 and 2
// * Stuff the bag with high-value ingredients where possible
pub fn explosive_investor() -> Strategy {
  Strategy(
    title: "Explosive Investor",
    pick_chip: fn(_turn, _bag, _pot, _bombs) {
      True
    },
  )
}
