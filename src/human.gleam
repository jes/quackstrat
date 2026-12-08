import qs
import strategy

import gleam/bool
import gleam/dict
import gleam/int
import gleam/list
import gleam/option
import gleam/io

import input.{input}

pub fn human_player(name) -> strategy.Strategy {
  strategy.Strategy(
    title: name,
    pick_chip: fn(turn, store, ctx) {
      #(store, pick_chip())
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

fn pick_chip() -> Bool {
  let assert Ok(my_input) = input(prompt: "Do you want to take another chip? [yn]")
  case my_input {
    "y" -> True
    "n" -> False
    _ -> pick_chip()
  }
}

fn max_affordable_chip(chip_costs: List(#(qs.Chip, Int)), coins: Int) -> Result(#(qs.Chip, Int), Nil) {
  chip_costs
    |> list.sort(fn(a, b) { int.compare(b.1, a.1) })
    |> list.find(fn(chip_cost) { chip_cost.1 <= coins })
}
