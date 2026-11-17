import qs
import strategy

import gleam/list
import gleam/option

pub type Player {
  Player(
    seat: Int,
    strategy: strategy.Strategy,
    ingredients: List(qs.Chip),
    victory_points: Int,
    rubies: Int,
    flask_full: Bool,
    droplet: Int,
    rat_tails: Int,
    turn_result: option.Option(TurnResult))
}

pub type TurnResult {
  TurnResult(
    position: Int,
    pot: List(qs.Chip),
    exploded: Bool,
    coins_spent: Int,
  )
}

pub fn get_players() {
  init_players([
    strategy.explosive_investor(),
    strategy.explosive_investor(),
    strategy.explosive_investor(),
    strategy.explosive_investor(),
  ])
}

fn init_players(strategies: List(strategy.Strategy)) -> List(Player) {
  list.index_map(strategies, fn(strategy, idx) {
    Player(
      seat: idx,
      strategy: strategy,
      ingredients: get_starting_ingredients(),
      victory_points: 0,
      rubies: 0,
      flask_full: True,
      droplet: 0,
      rat_tails: 0,
      turn_result: option.None,
    )
  })
}

fn get_starting_ingredients() -> List(qs.Chip) {
  list.flatten([[qs.GardenSpider(1), qs.Pumpkin, qs.CherryBomb(3)], list.repeat(qs.CherryBomb(2), 2), list.repeat(qs.CherryBomb(1), 4)])
}
