import qs
import strategy
import jes
import human

import gleam/int
import gleam/io
import gleam/json
import gleam/list
import gleam/option
import gleam/string

const max_memory_bytes = 128

pub fn warn_invalid_decision(strategy_name: String, reason: String) -> Nil {
  io.println(
    "Warning: " <> strategy_name <> " strategy made an invalid decision "
      <> "(" <> reason <> "); ignoring decision"
  )
}

pub fn retain_memory(strategy_name: String, previous: json.Json, candidate: json.Json) -> json.Json {
  let size = candidate |> json.to_string |> string.byte_size

  case size <= max_memory_bytes {
    True -> candidate
    False -> {
      io.println(
        "Warning: " <> strategy_name <> " strategy memory is " <> int.to_string(size) <> " bytes "
          <> "(maximum " <> int.to_string(max_memory_bytes) <> "); ignoring update"
      )
      previous
    }
  }
}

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

pub type ChipEvaluation {
  ChipEvaluation(
    store: json.Json,
    progress: TurnProgress,
    cherry_bomb_added: Bool,
  )
}

pub fn get_public_state(player: Player) -> qs.PublicState {
  qs.PublicState(
    player.seat,
    player.latest_purchases,
    player.turn_progress.pot,
    get_pot_position(player.turn_progress.pot, player.droplet, player.rat_tails),
    qs.calculate_bombs(player.turn_progress.pot) > 7,
    player.victory_points,
    player.rubies,
    player.flask_full,
    player.droplet,
    player.rat_tails,
  )
}

pub fn get_players() {
  init_players([
    jes.explosive_investor(),
    human.human_player("Player"),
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

pub fn get_turn_result(progress: TurnProgress, droplet: Int, rat_tails: Int, exploded: Bool) -> TurnResult {
  // Calculate how far we got on a turn with a completed (or exploded) potion
  let position = get_pot_position(progress.pot, droplet, rat_tails)

  // Pot is reversed here (chips were prepended during potions phase)
  // `coins_spent` will be set when `buy_ingredients()` is run
  TurnResult(position, list.reverse(progress.pot), exploded, 0)
}

pub fn get_pot_position(pot: List(qs.Chip), droplet: Int, rat_tails: Int) -> Int {
  droplet + rat_tails + list.fold(pot, 0, fn(position, chip) {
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

// This is called when we have removed a chip from the bag and not yet placed it in the pot.
// No bomb threshold calculations happen here.
pub fn evaluate_chip(
  turn: Int,
  store: json.Json,
  get_context: fn(TurnProgress) -> strategy.Context,
  strategy: strategy.Strategy,
  chip: qs.Chip,
  progress: TurnProgress,
) -> ChipEvaluation {
  case chip {
    qs.CherryBomb(_) ->
      ChipEvaluation(store, TurnProgress(progress.bag, [chip, ..progress.pot]), True)
    qs.CrowSkull(value) -> {
      // Let the player influence whether they want to take chip actions
      let new_pot = [chip, ..progress.pot]
      let new_progress = TurnProgress(progress.bag, new_pot)
      let context = get_context(new_progress)

      let #(candidate_store, take_action) = strategy.take_chip_action(turn, store, context, chip)
      let store = retain_memory(strategy.title, store, candidate_store)

      let selection = list.take(progress.bag, value)

      case take_action, selection {
        _, [] -> ChipEvaluation(store, new_progress, False)
        False, _ -> ChipEvaluation(store, new_progress, False)
        True, selection -> {
          let #(candidate_store, choice) = strategy.select_crowskull_chip(turn, store, context, selection)
          let store = retain_memory(strategy.title, store, candidate_store)

          case choice {
            option.Some(choice) -> {
              case list.contains(selection, choice) {
                True -> {
                  // We need to get the remaining ingredients in the bag minus this chip choice
                  let new_bag = remove_first_matching(progress.bag, fn(cmp) { cmp == choice })
                  evaluate_chip(turn, store, get_context, strategy, choice,
                    TurnProgress(qs.shuffle(new_bag), new_pot))
                }
                False -> {
                  warn_invalid_decision(
                    strategy.title,
                    "selected a Crow Skull chip that was not offered: " <> string.inspect(choice),
                  )
                  ChipEvaluation(store, TurnProgress(qs.shuffle(progress.bag), new_pot), False)
                }
              }
            }
            option.None ->
              ChipEvaluation(store, TurnProgress(qs.shuffle(progress.bag), new_pot), False)
          }
        }
      }
    }
    qs.Mandrake(_value) -> {
      // Let the player influence whether they want to take chip actions
      let new_pot = [chip, ..progress.pot]
      let new_progress = TurnProgress(progress.bag, new_pot)
      let context = get_context(new_progress)

      let #(candidate_store, take_action) = strategy.take_chip_action(turn, store, context, chip)
      let store = retain_memory(strategy.title, store, candidate_store)

      case take_action, progress.pot {
        // If we've got a cherry bomb in the last pot position, put it back in the bag
        True, [qs.CherryBomb(_) as bomb_chip, ..rest_of_pot]
          -> ChipEvaluation(
            store,
            TurnProgress(qs.shuffle([bomb_chip, ..progress.bag]), [chip, ..rest_of_pot]),
            False,
          )
        _, _ -> ChipEvaluation(store, new_progress, False)
      }
    }
    _ -> ChipEvaluation(store, TurnProgress(progress.bag, [chip, ..progress.pot]), False)
  }
}

fn remove_first_matching(ingredients: List(a), predicate: fn(a) -> Bool) -> List(a) {
  case ingredients {
    [] -> []
    [first, ..remaining] ->
      case predicate(first) {
        True -> remaining
        False -> [first, ..remove_first_matching(remaining, predicate)]
      }
  }
}
