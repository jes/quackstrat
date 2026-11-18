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
    turn_result: option.Option(TurnResult),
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

pub fn get_starting_ingredients() -> List(qs.Chip) {
  list.flatten([[qs.GardenSpider(1), qs.Pumpkin, qs.CherryBomb(3)], list.repeat(qs.CherryBomb(2), 2), list.repeat(qs.CherryBomb(1), 4)])
}

// Main "Potion Phase" function, to be called from main exactly once per player per turn
// This can return a modified player, as chip actions can influence chips, score, rubies, etc.
// Return value: (player, bag, pot, exploded)
pub fn prepare_potion(turn: Int, player: Player, bag: List(qs.Chip), pot: List(qs.Chip), bombs: Int)
  -> #(Player, List(qs.Chip), Bool) {
  // Invariant: pot has not exploded whenever prepare_potion is called
  // Bags are not re-shuffled by prepare_potion, ensure it is already done
  // Pots are built up in reverse order for ease of list manipulation

  case player.strategy.pick_chip(turn, bag, pot, bombs, player.rubies, player.flask_full) {
    False -> #(player, list.reverse(pot), False)
    True -> {
      // Pick a new chip from the (shuffled) bag
      case bag {
        [original_chip, ..rest_of_bag] -> {
          let chip = case original_chip {
            // Some chip logic needs to happen here, e.g. toadstool advancement. Needs to happen here,
            // otherwise the player can't act on the updated information and has an inaccurate pot.
            qs.Toadstool(value) -> {
              case list.count(pot, fn(chip) { chip == qs.Pumpkin }) {
                p if p > 2 -> qs.Toadstool(value + 2)
                p if p > 0 -> qs.Toadstool(value + 1)
                _ -> original_chip
              }
            }
            _ -> original_chip
          }

          let #(new_bag, new_pot, new_bombs) = evaluate_chip(player.strategy, chip, rest_of_bag, pot, bombs)

          case new_bombs {
            x if x > 7 -> #(player, list.reverse(new_pot), True)
            _ -> {
              case chip {
                qs.CherryBomb(_) -> {
                  // Decide whether the player wants to use their flask after drawing a cherry bomb
                  case player.flask_full && player.strategy.use_flask() {
                    True -> {
                      prepare_potion(turn, Player(..player, flask_full: False), list.shuffle(bag), pot, bombs)
                    }
                    False -> prepare_potion(turn, player, new_bag, new_pot, new_bombs)
                  }
                }
                _ -> prepare_potion(turn, player, new_bag, new_pot, new_bombs)
              }

            }
          }
        }
        [] -> #(player, list.reverse(pot), False)
      }
    }
  }
}

// Return value: (bag, pot, bombs)
// This is called when we have removed a chip from the bag and not yet placed it in the pot.
// No bomb threshold calculations happen here.
pub fn evaluate_chip(strategy: strategy.Strategy, chip: qs.Chip, bag: List(qs.Chip), pot: List(qs.Chip), bombs: Int)
  -> #(List(qs.Chip), List(qs.Chip), Int) {
  // TODO: strategy should be able to decide not to take chip actions once placed

  case chip {
    qs.CherryBomb(value) -> #(bag, [chip, ..pot], bombs + value)
    qs.CrowSkull(value) -> {
      // TODO decide based on strategy (including choosing none) instead of just picking first
      // e.g. ExplosiveInvestor might consider taking cherry bombs? ...or maybe not from a crow skull.
      let selection = list.take(bag, value)
      case selection {
        [] -> #(bag, [chip, ..pot], bombs)
        _ -> {
          case strategy.select_crowskull_chip(selection) {
            option.Some(choice) -> {
              // We need to get the remaining ingredients in the bag minus this chip choice
              let new_bag = remove_first_matching(bag, fn(cmp) { cmp == choice })
              evaluate_chip(strategy, choice, list.shuffle(new_bag), [chip, ..pot], bombs)
            }
            _ -> #(list.shuffle([chip, ..bag]), pot, bombs)
          }
        }
      }
    }
    qs.Mandrake(_value) -> {
      case pot {
        // If we've got a cherry bomb in the last pot position, put it back in the bag
        [qs.CherryBomb(bomb_value) as bomb_chip, ..rest_of_pot]
          -> #(list.shuffle([bomb_chip, ..bag]), [chip, ..rest_of_pot], bombs - bomb_value)
        _ -> #(bag, [chip, ..pot], bombs)
      }
    }
    _ -> #(bag, [chip, ..pot], bombs)
  }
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
