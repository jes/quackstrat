import qs

import gleam/dict
import gleam/int
import gleam/json
import gleam/list
import gleam/option

// TODO does this belong here or in `qs`? It can't live in player
pub type PublicState {
  PublicState(
    seat: Int,
    ingredients: List(qs.Chip),
    latest_purchases: List(qs.Chip),
    current_pot: List(qs.Chip),
    current_score: Int,
    exploded: Bool,
    victory_points: Int,
    rubies: Int,
    flask_full: Bool,
    droplet: Int,
    rat_tails: Int,
  )
}

pub type Context {
  PickChipCtx(
    Int,            // Seat
    List(qs.Chip),  // Ingredients
    List(qs.Chip),  // Pot
    Int,            // Bombs
    Int,            // Rubies
    Bool,           // Flask full
    Int,            // Droplet
    Int,            // Rat Tails
    List(PublicState),
  )
  UseFlaskCtx()
  RubyActionsCtx(
    Int,            // Rubies
    Bool,           // Flask full
    Int,            // Droplet
  )
  ExplosionChoiceCtx()
  BuyIngredientsCtx(
    List(qs.Chip),  // Ingredients
    Int,            // Coins
  )
  CrowSkullChoiceCtx(
    List(qs.Chip),  // Chips
  )
  ChipActionCtx(
    qs.Chip,        // Drawn chip
    List(qs.Chip),  // Current pot
  )
}

// Places where strategy matters:
// * Do they draw another chip?
// * Do they use flask?
// * If exploded, do they take VP or buy chips?
// * Do they spend rubies to advance droplet or refill flask?
pub type Strategy {
  Strategy(
    title: String,
    // TODO this is currently insufficient detail of competitor states
    pick_chip: fn(Int, json.Json, Context) -> #(json.Json, Bool),
    // TODO needs more params
    use_flask: fn(Int, json.Json, Context) -> #(json.Json, Bool),
    ruby_actions: fn(Int, json.Json, Context) -> #(json.Json, List(qs.RubyAction)),
    exploded_take_points: fn(Int, json.Json, Context) -> #(json.Json, Bool),
    buy_ingredients: fn(Int, json.Json, Context) -> #(json.Json, List(qs.Chip)),
    select_crowskull_chip: fn(Int, json.Json, Context) -> #(json.Json, option.Option(qs.Chip)),
    take_chip_action: fn(Int, json.Json, Context) -> #(json.Json, Bool),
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
    pick_chip: fn(turn, store, ctx) {
      let assert PickChipCtx(..) = ctx
      case turn {
        1 | 2 | 3 -> #(store, True)
        _ -> {
          #(store, qs.random(10) > 2)
        }
      }
    },
    use_flask: fn(_turn, store, _ctx) { #(store, True) },
    ruby_actions: fn(_turn, store, _ctx) { #(store, []) },
    exploded_take_points: fn(_turn, store, _ctx) { #(store, True) },
    buy_ingredients: fn(turn, store, ctx) {
      let assert BuyIngredientsCtx(_ingredients, coins) = ctx
      let chips = case turn {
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
      #(store, chips)
    },
    select_crowskull_chip: fn(_turn, store, _ctx) { #(store, option.None) },
    take_chip_action: fn(_turn, store, _ctx) { #(store, True) },
  )
}

fn max_affordable_chip(chip_costs: List(#(qs.Chip, Int)), coins: Int) -> Result(#(qs.Chip, Int), Nil) {
  chip_costs
    |> list.sort(fn(a, b) { int.compare(b.1, a.1) })
    |> list.find(fn(chip_cost) { chip_cost.1 <= coins })
}
