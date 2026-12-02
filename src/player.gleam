import qs
import strategy

import gleam/json
import gleam/list
import gleam/option

pub type Player {
  Player(
    seat: Int,
    store: json.Json,
    strategy: strategy.Strategy,
    ingredients: List(qs.Chip),
    latest_purchases: List(qs.Chip),
    victory_points: Int,
    rubies: Int,
    flask_full: Bool,
    droplet: Int,
    rat_tails: Int,
    turn_progress: TurnProgress,
    turn_result: option.Option(TurnResult),
  )
}

pub type TurnProgress {
  TurnProgress(
    bag: List(qs.Chip),
    pot: List(qs.Chip),
  )
}

pub type TurnResult {
  TurnResult(
    position: Int,
    pot: List(qs.Chip),
    exploded: Bool,
    coins_spent: Int,
  )
}

pub fn get_public_state(player: Player) -> qs.PublicState {
  qs.PublicState(
    player.seat,
    player.latest_purchases,
    player.turn_progress.pot,
    get_pot_position(player.turn_progress.pot),
    calculate_bombs(player.turn_progress.pot) > 7,
    player.victory_points,
    player.rubies,
    player.flask_full,
    player.droplet,
    player.rat_tails,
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
      store: json.null(),
      strategy: strategy,
      ingredients: get_starting_ingredients(),
      latest_purchases: [],
      victory_points: 0,
      rubies: 0,
      flask_full: True,
      droplet: 0,
      rat_tails: 0,
      turn_progress: TurnProgress([], []),
      turn_result: option.None,
    )
  })
}

pub fn get_starting_ingredients() -> List(qs.Chip) {
  list.flatten([[qs.GardenSpider(1), qs.Pumpkin, qs.CherryBomb(3)], list.repeat(qs.CherryBomb(2), 2), list.repeat(qs.CherryBomb(1), 4)])
}

// TODO does this need to move to `qs` so users can call it from strategy?
pub fn get_pot_position(pot: List(qs.Chip)) -> Int {
  list.fold(pot, 0, fn(position, chip) {
    case chip {
      qs.CherryBomb(v) -> position + v
      qs.Pumpkin -> position + 1
      qs.CrowSkull(v) -> position + v
      qs.Toadstool(v) -> position + v
      qs.Mandrake(v) -> position + v
      qs.Hawkmoth -> position + 1
      qs.GardenSpider(v) -> position + v
      qs.GhostBreath -> position + 1
    }
  })
}

pub fn get_turn_result(progress: TurnProgress, exploded: Bool) -> TurnResult {
  // Calculate how far we got on a turn with a completed (or exploded) potion
  let position = get_pot_position(progress.pot)

  // Pot is reversed here (chips were prepended during potions phase)
  // `coins_spent` will be set when `buy_ingredients()` is run
  TurnResult(position, list.reverse(progress.pot), exploded, 0)
}

// This is called when we have removed a chip from the bag and not yet placed it in the pot.
// No bomb threshold calculations happen here.
pub fn evaluate_chip(turn: Int, store: json.Json, strategy: strategy.Strategy, chip: qs.Chip, progress: TurnProgress) -> #(json.Json, TurnProgress) {
  case chip {
    qs.CherryBomb(_) -> #(store, TurnProgress(progress.bag, [chip, ..progress.pot]))
    qs.CrowSkull(value) -> {
      // Let the player influence whether they want to take chip actions
      let ctx = strategy.ChipActionCtx(chip, progress.pot)
      let take_action = strategy.take_chip_action(turn, store, ctx)

      let selection = list.take(progress.bag, value)
      case take_action, selection {
        _, [] -> #(store, TurnProgress(progress.bag, [chip, ..progress.pot]))
        #(store, False), _ -> #(store, TurnProgress(progress.bag, [chip, ..progress.pot]))
        #(store, True), selection -> {
          case strategy.select_crowskull_chip(turn, store, strategy.CrowSkullChoiceCtx(selection)) {
            #(store, option.Some(choice)) -> {
              // We need to get the remaining ingredients in the bag minus this chip choice
              let new_bag = remove_first_matching(progress.bag, fn(cmp) { cmp == choice })
              evaluate_chip(turn, store, strategy, choice,
                TurnProgress(qs.shuffle(new_bag), [chip, ..progress.pot]))
            }
            #(store, _) -> #(store, TurnProgress(qs.shuffle([chip, ..progress.bag]), progress.pot))
          }
        }
      }
    }
    qs.Mandrake(_value) -> {
      // Let the player influence whether they want to take chip actions
      let ctx = strategy.ChipActionCtx(chip, progress.pot)
      let take_action = strategy.take_chip_action(turn, store, ctx)

      case take_action, progress.pot {
        // If we've got a cherry bomb in the last pot position, put it back in the bag
        #(store, True), [qs.CherryBomb(_) as bomb_chip, ..rest_of_pot]
          -> #(store, TurnProgress(qs.shuffle([bomb_chip, ..progress.bag]), [chip, ..rest_of_pot]))
        #(store, _), _ -> #(store, TurnProgress(progress.bag, [chip, ..progress.pot]))
      }
    }
    _ -> #(store, TurnProgress(progress.bag, [chip, ..progress.pot]))
  }
}

// TODO does this need to move to `qs` so users can call it from strategy?
pub fn calculate_bombs(pot: List(qs.Chip)) -> Int {
  pot |> list.fold(0, fn(acc, chip) {
    case chip {
      qs.CherryBomb(value) -> acc + value
      _ -> acc
    }
  })
}

fn remove_first_matching(ingredients: List(qs.Chip), predicate: fn(qs.Chip) -> Bool) -> List(qs.Chip) {
  case ingredients {
    [] -> []
    [first, ..remaining] ->
      case predicate(first) {
        True -> remaining
        False -> [first, ..remove_first_matching(remaining, predicate)]
      }
  }
}
