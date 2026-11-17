import qs

// Places where strategy matters:
// * Do they draw another chip?
// * Do they use flask?
// * If exploded, do they take VP or buy chips?
// * Do they spend rubies to advance droplet or refill flask?
pub type Strategy {
  Strategy(
    title: String,
    pick_chip: fn(Int, List(qs.Chip), List(qs.Chip), Int, Int, Bool) -> Bool,
    use_flask: fn() -> Bool,
    ruby_actions: fn(Int, Int) -> List(qs.RubyAction),
    exploded_take_points: fn(Int) -> Bool,
    buy_ingredients: fn(Int, List(qs.Chip), Int) -> List(qs.Chip),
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
// * Deliberately bust on turns 1 and 2
// * Stuff the bag with high-value ingredients where possible
pub fn explosive_investor() -> Strategy {
  Strategy(
    title: "Explosive Investor",
    pick_chip: fn(_turn, _bag, _pot, _bombs, _rubies, _flask_full) {
      True
    },
    use_flask: fn() { True },
    ruby_actions: fn(_turn, _rubies) { [] },
    exploded_take_points: fn(_turn) { True },
    buy_ingredients: fn(_turn, _bag, _coins) { [] },
  )
}
