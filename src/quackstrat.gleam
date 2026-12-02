import gleam/json
import strategy
import qs
import player

import gleam/dict
import gleam/list
import gleam/int
import gleam/io
import gleam/option
import gleam/result
import gleam/string

const num_players = 4

// Scoring positions on the board game scoring track (up to 50) *after* which there are rat tails
pub const initial_rat_tails = [1, 4, 7, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 32, 34, 36, 38, 40, 42, 44, 46, 48]

// Data clarifications:
// * ingredients = list of all chips carried from one turn to the next
// * bag = list of chips that are currently in the player's hand (not the pot)
// * pot = list of chips in the potion, collected in reverse order during potions phase
//
// * points = victory points, around the central tracker
// * score = turn result that can be spent on new ingredient chips

pub type Game {
  Game(turn: Int, players: List(player.Player))
}

pub fn main() -> Nil {
  let players = player.get_players()
  let game = Game(1, players)
  let result = run_game(game)

  io.println("")
  io.println("Player " <> int.to_string(result.winner_seat) <> " (" <> result.winner_strategy <> ") "
    <> "wins with " <> int.to_string(result.winner_points) <> " points!")

  case list.first(result.standings) {
    Ok(winner) -> io.println("Final bag contents: " <> string.inspect(list.reverse(winner.2)))
    _ -> Nil
  }
}

fn run_potion_round(players: List(player.Player), turn: Int) -> List(player.Player) {
  // For each player, allow them to play one turn if they don't already have a result
  let players = list.map(players, fn(player) {
    let progress = player.turn_progress

    // Build Pick Chip Context
    let ctx = strategy.PickChipCtx(
      player.seat,
      player.ingredients,
      progress.pot,
      player.calculate_bombs(progress.pot),
      player.rubies,
      player.flask_full,
      player.droplet,
      player.rat_tails,
      [], // XXX
    )

    // There is no lazy evaluation in this case, but that's ok because we only update the store
    // when the player has actually made a decision.
    case player.turn_result, player.strategy.pick_chip(turn, player.store, ctx) {
      // Player already has a result, no further action
      option.Some(_), _ -> {
        qs.debug("Player " <> int.to_string(player.seat) <> " already has a result")
        player
      }

      // Player elects to stop drawing chips, calculate result
      option.None, #(store, False) -> {
        qs.debug("Player " <> int.to_string(player.seat) <> " elects to stop")
        let turn_result = player.get_turn_result(progress, False)
        player.Player(..player, store: store, turn_result: option.Some(turn_result))
      }

      // Player picks a new chip from their (already shuffled) bag
      option.None, #(store, True) -> {
        case progress.bag {

          [] -> {
            qs.debug("Player " <> int.to_string(player.seat) <> " has no chips left")
            // Player has no more chips, calculate result
            let turn_result = player.get_turn_result(progress, False)
            player.Player(..player, store: store, turn_result: option.Some(turn_result))
          }

          [original_chip, ..rest_of_bag] -> {
            // Some chip logic needs to happen here, e.g. toadstool advancement. Needs to happen here,
            // otherwise the player can't act on the updated information and has an inaccurate pot.
            qs.debug("Player " <> int.to_string(player.seat) <> " picks a " <> string.inspect(original_chip))
            let chip = case original_chip {
              qs.Toadstool(value) -> {
                case list.count(progress.pot, fn(chip) { chip == qs.Pumpkin }) {
                  p if p > 2 -> qs.Toadstool(value + 2)
                  p if p > 0 -> qs.Toadstool(value + 1)
                  _ -> original_chip
                }
              }
              _ -> original_chip
            }

            // Evaluate this chip and return an updated turn state
            let #(store, updated_progress) = player.evaluate_chip(
              turn, store, player.strategy, chip, player.TurnProgress(rest_of_bag, progress.pot)
            )
            qs.debug("Player " <> int.to_string(player.seat) <> " picks a " <> string.inspect(original_chip)
              <> ", bombs is now " <> int.to_string(player.calculate_bombs(updated_progress.pot)))

            case player.calculate_bombs(updated_progress.pot) {
              bombs if bombs > 7 -> { // Exploded!
                qs.debug("Player " <> int.to_string(player.seat) <> " exploded!")
                let turn_result = player.get_turn_result(updated_progress, True)
                player.Player(..player, store: store, turn_result: option.Some(turn_result))
              }
              _ -> {
                case chip {
                  qs.CherryBomb(_) -> {
                    // Decide whether the player wants to use their flask after drawing a cherry bomb
                    case player.flask_full {
                      True -> {
                        case player.strategy.use_flask(turn, store, strategy.UseFlaskCtx) {
                          #(store, True) -> {
                            // This uses the _old_ progress state because we've returned the chip
                            let turn_progress = player.TurnProgress(qs.shuffle(progress.bag), progress.pot)
                            player.Player(..player, store: store, flask_full: False, turn_progress: turn_progress)
                          }
                          #(store, False) -> {
                            // Seems redundant but the player might want to update their store after declining flask
                            player.Player(..player, store: store, turn_progress: updated_progress)
                          }
                        }
                      }
                      False -> player.Player(..player, store: store, turn_progress: updated_progress)
                    }
                  }
                  _ -> player.Player(..player, store: store, turn_progress: updated_progress)
                }
              }
            }
          }
        }
      }
    }
  })

  let turn_completed = list.fold(players, True, fn(acc, p) { acc && option.is_some(p.turn_result) })
  case turn_completed {
    True -> players
    False -> run_potion_round(players, turn)
  }
}

fn run_game(game: Game) -> qs.GameResult {
  io.println("")
  io.println("Turn " <> int.to_string(game.turn))

  // Global Turn Actions
  // * Give players rat tails from turn 2 onwards
  // * At the start of turn 6, give everyone an extra 1-value cherry bomb
  // ...other global changes are handled elsewhere, e.g. available chips
  let players = case game.turn {
    1 -> game.players
    6 -> assign_rat_tails(give_cherry_bomb(game.players))
    _ -> assign_rat_tails(game.players)
  }

  // Potions Phase
  let players = players
    |> list.map(fn(p) {
      player.Player(..p,
        turn_progress: player.TurnProgress(qs.shuffle(p.ingredients), []),
        turn_result: option.None,
      )
    })
    |> run_potion_round(game.turn)

  // Evaluation Phase A: Bonus Die
  let highest_eligible_position = players
    |> list.filter_map(fn(p) {
      case p.turn_result {
        option.Some(player.TurnResult(position, _, False, _)) -> Ok(position)
        _ -> Error(Nil)
      }
    })
    |> list.max(int.compare)
    |> result.unwrap(-1)
  qs.debug("Highest eligible position: " <> int.to_string(highest_eligible_position))

  let players = list.map(players, fn(p) {
    case p.turn_result {
      option.Some(player.TurnResult(position, _, False, _)) if position == highest_eligible_position -> {
        let bonus_die = roll_bonus_die()
        qs.debug("Bonus die awarded to player " <> int.to_string(p.seat) <> ", who rolls " <> string.inspect(bonus_die))

        case bonus_die {
          qs.BonusVP(value) -> player.Player(..p, victory_points: p.victory_points + value)
          qs.BonusRuby -> player.Player(..p, rubies: p.rubies + 1)
          qs.BonusDroplet -> player.Player(..p, droplet: p.droplet + 1)
          qs.BonusPumpkin -> player.Player(..p, ingredients: [qs.Pumpkin, ..p.ingredients])
        }
      }
      _ -> p
    }
  })

  // Evaluation Phase B: Chip Actions
  let players = list.map(players, fn(p) {
    let assert option.Some(player.TurnResult(_, pot, _, _)) = p.turn_result as "No turn result found"

    let neighbour_pots = get_neighbours(players, p)
      |> list.map(fn(neighbour) {
        let assert option.Some(player.TurnResult(_, neighbour_pot, _, _)) = neighbour.turn_result
        neighbour_pot
      })

    let #(extra_rubies, extra_points, extra_droplet) = calculate_chip_bonuses(pot, neighbour_pots)

    player.Player(..p,
      rubies: p.rubies + extra_rubies,
      victory_points: p.victory_points + extra_points,
      droplet: p.droplet + extra_droplet,
    )
  })

  // Evaluation Phase C, D, E: Rubies, Victory Points, Buy Chips
  let players = list.map(players, fn(p) {
    let assert option.Some(player.TurnResult(position, pot, exploded, _)) = p.turn_result
      as { "No turn result found for " <> p.strategy.title <> " on turn " <> int.to_string(game.turn) }
    let #(rubies, points, score) = board_scores(position, p.droplet, p.rat_tails)

    case exploded {
      False -> {

        // If the player hasn't exploded, award them both victory points and new ingredients
        let #(store, new_chips) = p.strategy.buy_ingredients(game.turn, p.store, strategy.BuyIngredientsCtx(p.ingredients, score))
        qs.debug("Player " <> int.to_string(p.seat) <> " (" <> int.to_string(score) <> " coins) buying chips " <> string.inspect(new_chips))

        case validate_new_ingredients(game.turn, score, new_chips) {
          Ok(new_chip_cost) -> {
            player.Player(..p,
              store: store,
              rubies: p.rubies + rubies,
              victory_points: p.victory_points + points,
              ingredients: list.append(p.ingredients, new_chips),
              latest_purchases: new_chips,
              turn_result: option.Some(player.TurnResult(position, pot, exploded, new_chip_cost))
            )
          }
          Error(problem) -> {
            panic as { "Invalid ingredient selection by " <> p.strategy.title <> ": " <> problem }
          }
        }
      }

      True -> {
        case p.strategy.exploded_take_points(game.turn, p.store, strategy.ExplosionChoiceCtx) {

          // If player has exploded and takes the points, they don't select new ingredients
          #(store, True) -> {
            player.Player(..p,
              store: store,
              rubies: p.rubies + rubies,
              victory_points: p.victory_points + points,
              latest_purchases: []
            )
          }

          // If the player has exploded and takes new chips, update ingredients and spent coins
          #(store, False) -> {
            // Little bit of duplication here, fite me
            let #(store, new_chips) = p.strategy.buy_ingredients(game.turn, store, strategy.BuyIngredientsCtx(p.ingredients, score))
            qs.debug("Player " <> int.to_string(p.seat) <> " (" <> int.to_string(score) <> " coins) buying chips " <> string.inspect(new_chips))

            case validate_new_ingredients(game.turn, score, new_chips) {
              Ok(new_chip_cost) -> {
                player.Player(..p,
                  store: store,
                  rubies: p.rubies + rubies,
                  ingredients: list.append(p.ingredients, new_chips),
                  latest_purchases: new_chips,
                  turn_result: option.Some(player.TurnResult(position, pot, exploded, new_chip_cost))
                )
              }
              Error(problem) -> {
                panic as { "Invalid ingredient selection by " <> p.strategy.title <> ": " <> problem }
              }
            }
          }
        }
      }
    }
  })

  // Evaluation Phase F: End of Turn (spending rubies)
  let players = list.map(players, fn(p) {
    let #(store, ruby_actions) = p.strategy.ruby_actions(game.turn, p.store, strategy.RubyActionsCtx(p.rubies, p.flask_full, p.droplet))
    case validate_ruby_actions(ruby_actions, p.rubies, p.flask_full) {
      Ok(ruby_results) -> {
        let #(droplet_moves, flask_refill) = ruby_results
        player.Player(..p,
          store: store,
          rubies: p.rubies - { list.length(ruby_actions) * 2 },
          droplet: p.droplet + droplet_moves,
          flask_full: p.flask_full || flask_refill,
        )
      }
      Error(problem) -> {
        panic as { "Invalid ruby actions by " <> p.strategy.title <> ": " <> problem }
      }
    }
  })

  // Output a nice summary for each player turn
  list.map(players, fn(p) {
    let assert option.Some(player.TurnResult(position, pot, exploded, _)) = p.turn_result
    let turn_summary = "Player " <> int.to_string(p.seat) <> " (" <> p.strategy.title <> "): "
      <> int.to_string(p.rat_tails) <> " rat tail(s), "
      <> int.to_string(list.length(pot)) <> "/" <> int.to_string(list.length(p.ingredients)) <> " chips in pot, "
      <> "position " <> int.to_string(position)
    case exploded {
      True -> io.println(turn_summary <> " [exploded] -> " <> int.to_string(p.victory_points) <> " VP")
      False -> io.println(turn_summary <> " -> " <> int.to_string(p.victory_points) <> " VP")
    }
  })

  // Set up next turn or calculate the winner if the game is completed
  case game.turn {
    9 -> {
      let players = list.map(players, fn(p) {
        let assert option.Some(player.TurnResult(position, _, _, coins_spent)) = p.turn_result
        let #(rubies, _, score) = board_scores(position, p.droplet, p.rat_tails)

        // Award players a point per 2 rubies or 5 coins
        player.Player(..p,
          victory_points: p.victory_points + { p.rubies + rubies / 2 } + { { score - coins_spent } / 5 }
        )
      })

      let results = players |> list.sort(fn(a, b) { int.compare(b.victory_points, a.victory_points) })
      let standings = results |> list.map(fn(p) { #(p.strategy.title, p.victory_points, p.ingredients) })
      let assert Ok(winner) = list.first(results)

      qs.GameResult(standings, winner.victory_points, winner.seat, winner.strategy.title)
    }
    _ -> run_game(Game(game.turn + 1, list.map(players, fn(p) { player.Player(..p, turn_result: option.None) })))
  }
}

fn get_neighbours(players: List(player.Player), this: player.Player) -> List(player.Player) {
  assert list.length(players) == num_players as "Only 4-player games are supported"

  let left_idx = { this.seat + num_players - 1 } % num_players
  let right_idx = { this.seat + 1 } % num_players

  let neighbours = players |> list.filter(fn(p) { p.seat == left_idx || p.seat == right_idx })
  neighbours
}

fn assign_rat_tails(players: List(player.Player)) -> List(player.Player) {
  let highest_points = players
    |> list.map(fn(p) { p.victory_points })
    |> list.max(int.compare)
    |> result.unwrap(0)
  let rat_tail_positions = rat_tail_positions(highest_points, initial_rat_tails)

  list.map(players, fn(p) {
    player.Player(..p, rat_tails: calculate_rat_tails(rat_tail_positions, highest_points, p.victory_points))
  })
}

pub fn calculate_rat_tails(rat_tail_positions: List(Int), highest_points: Int, current_points: Int) -> Int {
    list.count(rat_tail_positions, fn(i) { i >= current_points && i < highest_points })
}

fn give_cherry_bomb(players: List(player.Player)) -> List(player.Player) {
  list.map(players, fn(p) {
    player.Player(..p, ingredients: [qs.CherryBomb(1), ..p.ingredients])
  })
}

fn validate_new_ingredients(turn: Int, coins: Int, chips: List(qs.Chip)) -> Result(Int, String) {
  let available_chip_costs = qs.available_chip_costs(turn)

  // Chips are valid for this game turn
  let valid_chips = chips |> list.fold(True, fn(acc, chip) {
    acc && dict.has_key(available_chip_costs, chip)
  })

  // Up to 2 chips, must be unique types
  let valid_pairs = case chips {
    [] -> True
    [_] -> True
    [qs.Pumpkin, qs.Pumpkin] -> False
    [qs.CrowSkull(_), qs.CrowSkull(_)] -> False
    [qs.Toadstool(_), qs.Toadstool(_)] -> False
    [qs.Mandrake(_), qs.Mandrake(_)] -> False
    [qs.Hawkmoth, qs.Hawkmoth] -> False
    [qs.GardenSpider(_), qs.GardenSpider(_)] -> False
    [qs.GhostBreath, qs.GhostBreath] -> False
    [_, _] -> True
    _ -> False
  }

  // Can't exceed the coins available
  let total_cost = chips |> list.fold(0, fn(acc, chip) {
    let chip_cost = dict.get(available_chip_costs, chip)
    acc + result.unwrap(chip_cost, 0)
  })

  case valid_chips && valid_pairs && total_cost <= coins {
    True -> Ok(total_cost)
    False -> Error(
      "tried to spend " <> int.to_string(total_cost) <> " coins on "
      <> string.inspect(chips) <> " with a budget of " <> int.to_string(coins)
    )
  }
}

fn validate_ruby_actions(ruby_actions: List(qs.RubyAction), rubies: Int, flask_full: Bool) -> Result(#(Int, Bool), String) {
  // Can't spend more rubies than we have
  let actions_available = rubies / 2
  case list.length(ruby_actions) <= actions_available {
    False -> Error("not enough rubies")
    True -> {

      // Can't refill a filled flask
      let num_refills = ruby_actions |> list.count(fn(action) { action == qs.RefillFlask })
      let valid_refills = case num_refills {
        0 -> True
        1 -> !flask_full
        _ -> False
      }
      case valid_refills {
        False -> Error("tried to refill a full flask")
        True -> {
            let droplet_moves = list.count(ruby_actions, fn(action) { action == qs.MoveDroplet })
            let flask_refill = list.contains(ruby_actions, qs.RefillFlask)

            Ok(#(droplet_moves, flask_refill))
        }
      }
    }
  }
}

pub fn calculate_chip_bonuses(pot: List(qs.Chip), neighbour_pots: List(List(qs.Chip))) -> #(Int, Int, Int) {
  // Tally bonuses from Spiders, Ghosts and Moths
  let spider_rubies = pot
    |> list.reverse
    |> list.take(2)
    |> list.count(fn(chip) {
      case chip {
        qs.GardenSpider(_) -> True
        _ -> False
      }
    })

  let ghost_breaths = pot
    |> list.count(fn(chip) { chip == qs.GhostBreath })

  let hawkmoths = pot
    |> list.count(fn(chip) { chip == qs.Hawkmoth })
  let moth_wins = neighbour_pots
    |> list.count(fn(neighbour_pot) {
      list.count(neighbour_pot, fn(neighbour_chip) { neighbour_chip == qs.Hawkmoth }) < hawkmoths
    })

  // Ghosts & Moths award a ruby on exactly 2 chips or 2 wins respectively
  let extra_rubies = spider_rubies + case ghost_breaths, moth_wins {
    2, 2 -> 2
    2, _ -> 1
    _, 2 -> 1
    _, _ -> 0
  }

  let extra_points = case ghost_breaths {
    0 -> 0
    1 | 2 -> 1
    _ -> 2
  }

  // Ghosts & Moths both award a droplet on 3+ chips or any wins respectively
  let extra_droplet = case ghost_breaths, moth_wins {
    g, m if g > 2 && m > 0 -> 2
    g, _ if g > 2 -> 1
    _, m if m > 0 -> 1
    _, _ -> 0
  }

  #(extra_rubies, extra_points, extra_droplet)
}

// Given a highest point total, get the positions on the infinite scoring track with rat tails
pub fn rat_tail_positions(highest_points: Int, accumulator: List(Int)) -> List(Int) {
  // The accumulator offset is only correct if the accumulator is primed
  assert !list.is_empty(accumulator)

  let highest_tail = accumulator |> list.last |> result.unwrap(0)

  case highest_tail {
    t if t >= highest_points -> accumulator
    // If we've advanced beyond the end of the scoring track, lay another set of rat tails
    _ -> rat_tail_positions(highest_points, list.append(accumulator, list.map(initial_rat_tails, fn(r) {
      r + highest_tail + 2
    })))
  }
}

fn roll_bonus_die() -> qs.BonusDie {
  // Possibly syntax overkill, sue me
  [qs.BonusVP(1), qs.BonusVP(2), qs.BonusRuby, qs.BonusDroplet, qs.BonusPumpkin]
    |> qs.shuffle
    |> list.first
    |> result.unwrap(qs.BonusPumpkin)
}

// Return value: rubies, victory points, score
// TODO should this be in `qs`?
// TODO instruct users that they can use functions like this, particularly in pick_chip
fn board_scores(position: Int, droplet: Int, rat_tails: Int) -> #(Int, Int, Int) {
  let position = position + droplet + rat_tails

  let rubies = case position {
    5 | 9 | 13 | 16 | 20 | 24 | 28 | 30 | 34 | 36 | 40 | 42 | 46 | 50 | 52 -> 1
    _ -> 0
  }

  let points = case position {
    p if p < 6 -> 0
    p if p < 10 -> 1
    p if p < 14 -> 2
    p if p < 18 -> 3
    p if p < 22 -> 4
    p if p < 26 -> 5
    p if p < 29 -> 6
    p if p < 32 -> 7
    p if p < 35 -> 8
    p if p < 38 -> 9
    p if p < 41 -> 10
    p if p < 44 -> 11
    p if p < 48 -> 12
    p if p < 51 -> 13
    p if p < 53 -> 14
    _ -> 15
  }

  let score = case position {
    p if p < 15 -> p
    p if p > 52 -> 35
    p -> 15 + {p - 15} / 2
  }

  #(rubies, points, score)
}
