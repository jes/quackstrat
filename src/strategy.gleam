import qs

import gleam/dict
import gleam/int
import gleam/list
import gleam/option

// Keep it third-party friendly in here, limited custom types, precompute things

// Places where strategy matters:
// * Do they draw another chip?
// * Do they use flask?
// * If exploded, do they take VP or buy chips?
// * Do they spend rubies to advance droplet or refill flask?
pub type Strategy {
  Strategy(
    title: String,
    // TODO this is currently insufficient detail of competitor states
    pick_chip: fn(Int, List(qs.Chip), List(qs.Chip), Int, Int, Bool) -> Bool,
    // TODO needs more params
    use_flask: fn(Int) -> Bool,
    ruby_actions: fn(Int, Int) -> List(qs.RubyAction),
    exploded_take_points: fn(Int) -> Bool,
    buy_ingredients: fn(Int, List(qs.Chip), Int) -> List(qs.Chip),
    select_crowskull_chip: fn(Int, List(qs.Chip)) -> option.Option(qs.Chip),
    take_chip_action: fn(Int, qs.Chip, List(qs.Chip)) -> Bool,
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
    pick_chip: fn(turn, _bag, _pot, _bombs, _rubies, _flask_full) {
      case turn {
        1 | 2 | 3 -> True
        _ -> {
          qs.random(10) > 2
        }
      }
    },
    use_flask: fn(_turn) { True },
    ruby_actions: fn(_turn, _rubies) { [] },
    exploded_take_points: fn(_turn) { True },
    buy_ingredients: fn(turn, _bag, coins) {
      case turn {
        9 -> []
        _ -> {
          // Optimise for high-value single chips instead of maximising cost
          let chip_costs = dict.to_list(qs.available_chip_costs(turn))
          case max_affordable_chip(chip_costs, coins) {
            Ok(choice_1) -> {
              case max_affordable_chip(chip_costs, coins - choice_1.1) {
                Ok(choice_2) -> [choice_1.0, choice_2.0]
                _ -> [choice_1.0]
              }
            }
            _ -> []
          }
        }
      }
    },
    select_crowskull_chip: fn(_turn, _chips) { option.None },
    take_chip_action: fn(_turn, _chip, _pot) { True },
  )
}

fn max_affordable_chip(chip_costs: List(#(qs.Chip, Int)), coins: Int) -> Result(#(qs.Chip, Int), Nil) {
  chip_costs
    |> list.sort(fn(a, b) { int.compare(b.1, a.1) })
    |> list.find(fn(chip_cost) { chip_cost.1 <= coins })
}
