import qs

import gleam/dict
import gleam/int
import gleam/io
import gleam/json
import gleam/list
import gleam/option
import gleam/string

// "128 bytes ought to be enough for anyone" -- Bill Gates
const max_memory_bytes = 128

pub fn retain_memory(strategy_name: String, previous: json.Json, candidate: json.Json) -> json.Json {
  let size = candidate |> json.to_string |> string.byte_size

  case size <= max_memory_bytes {
    True -> candidate
    False -> {
      io.println(
        "Warning: " <> strategy_name <> " strategy memory is " <> int.to_string(size)
          <> " bytes (maximum " <> int.to_string(max_memory_bytes) <> "); ignoring update",
      )
      previous
    }
  }
}

pub type Context {
  DecisionCtx(
    seat: Int,
    ingredients: List(qs.Chip),
    pot: List(qs.Chip),
    bombs: Int,
    rubies: Int,
    flask_full: Bool,
    droplet: Int,
    rat_tails: Int,
    opponents: List(qs.PublicState),
  )
}

// Interface for strategies to implement
pub type Strategy {
  Strategy(
    title: String,
    pick_chip: fn(Int, json.Json, Context) -> #(json.Json, Bool),
    use_flask: fn(Int, json.Json, Context) -> #(json.Json, Bool),
    ruby_actions: fn(Int, json.Json, Context) -> #(json.Json, List(qs.RubyAction)),
    exploded_take_points: fn(Int, json.Json, Context) -> #(json.Json, Bool),
    buy_ingredients: fn(Int, json.Json, Context, Int) -> #(json.Json, List(qs.Chip)),
    select_crowskull_chip: fn(Int, json.Json, Context, List(qs.Chip)) -> #(json.Json, option.Option(qs.Chip)),
    take_chip_action: fn(Int, json.Json, Context, qs.Chip) -> #(json.Json, Bool),
  )
}

// Explosive Investor
// Focus on aggressively drawing chips from the bag.
// * Deliberately bust on turns 1 and 2
// * Stuff the bag with high-value ingredients where possible
pub fn explosive_investor() -> Strategy {
  Strategy(
    title: "Explosive Investor",
    pick_chip: fn(turn, store, ctx) {
      case turn {
        1 | 2 | 3 -> #(store, True)
        _ -> {
          case ctx.bombs {
            0 | 1 | 2 | 3 | 4 | 5 -> #(store, True)
            _ -> {
              // If we have more than 5 bombs, flip a coin
              #(store, qs.random(2) == 1)
            }
          }
        }
      }
    },
    use_flask: fn(_turn, store, _ctx) { #(store, True) },
    ruby_actions: fn(_turn, store, _ctx) { #(store, []) },
    exploded_take_points: fn(_turn, store, _ctx) { #(store, True) },
    buy_ingredients: fn(turn, store, _ctx, coins) {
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
    select_crowskull_chip: fn(_turn, store, _ctx, _selection) { #(store, option.None) },
    take_chip_action: fn(_turn, store, _ctx, _chip) { #(store, True) },
  )
}

fn max_affordable_chip(chip_costs: List(#(qs.Chip, Int)), coins: Int) -> Result(#(qs.Chip, Int), Nil) {
  chip_costs
    |> list.sort(fn(a, b) { int.compare(b.1, a.1) })
    |> list.find(fn(chip_cost) { chip_cost.1 <= coins })
}
