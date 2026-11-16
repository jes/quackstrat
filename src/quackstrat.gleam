import qs
import player

import gleam/option
import gleam/bool
import gleam/list
import gleam/int
import gleam/io
import gleam/result

const num_players = 4
const bomb_threshold = 7

// Scoring positions on the board game scoring track (up to 50) *after* which there are rat tails
const initial_rat_tails = [1, 4, 7, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 32, 34, 36, 38, 40, 42, 44, 46, 48]

// Data clarifications:
// * ingredients = list of all chips carried from one turn to the next
// * bag = list of chips that are currently in the player's hand (not the pot)
//
// * points = victory points, around the central tracker
// * score = turn result that can be spent on new ingredient chips

pub type Game {
  Game(turn: Int, players: List(player.Player))
}

pub fn main() -> Nil {
  let players = player.get_players()
  let game = Game(1, players)
  run_game(game)

  Nil
}

fn run_game(game: Game) -> qs.GameResult {
  io.println("")
  io.println("Running stage " <> int.to_string(game.turn))

  // Give players rat tails from stage 2 onwards
  let players = case game.turn {
    1 -> game.players
    _ -> assign_rat_tails(game.players)
  }

  let players = list.map(players, fn(p) {
    // Potions Phase
    let #(player, bag, pot, exploded) = prepare_potion(game.turn, p, list.shuffle(p.ingredients), [], 0)
    io.println("Player " <> int.to_string(p.seat) <> " explosion: " <> bool.to_string(exploded))

    // TODO have we recorded whether the flask has been used on the player object anywhere?

    // Evaluation Phase starts, calculate how far we got
    let turn_position = list.fold(pot, 0, fn(position, chip) {
      case chip {
        qs.CherryBomb(v) -> position + v
        qs.Pumpkin -> position + 1
        qs.CrowSkull(v) -> position + v
        qs.Toadstool(v) -> position + v
        qs.Mandrake(v) -> position + v
        qs.Hawkmoth -> position + 1 // TODO
        qs.GardenSpider(v) -> position + v // TODO
        qs.GhostBreath -> position + 1 // TODO
      }
    })
    player.Player(..player, turn_result: option.Some(player.TurnResult(turn_position, pot, exploded)))
  })

  // Evaluation Phase A: Bonus Die
  let highest_eligible_position = players
    |> list.filter_map(fn(p) {
      case p.turn_result {
        option.Some(player.TurnResult(position, _, False)) -> Ok(position)
        _ -> Error(Nil)
      }
    })
    |> list.max(int.compare)
    |> result.unwrap(0)

  let players = list.map(players, fn(p) {
    let bonus_die = case p.turn_result {
      option.Some(player.TurnResult(position, _, False)) if position == highest_eligible_position -> {
        // io.println("Player " <> int.to_string(p.seat) <> " awarded bonus die")
        True
      }
      _ -> False
    }

    case bonus_die {
      True -> {
        let bonus_die = roll_bonus_die()
        // io.println("Bonus die roll is " <> string.inspect(bonus_die))
        case bonus_die {
          qs.BonusVP(value) -> player.Player(..p, victory_points: p.victory_points + value)
          qs.BonusRuby -> player.Player(..p, rubies: p.rubies + 1)
          qs.BonusDroplet -> player.Player(..p, droplet: p.droplet + 1)
          qs.BonusPumpkin -> player.Player(..p, ingredients: [qs.Pumpkin, ..p.ingredients])
        }
      }
      False -> p
    }
  })

  // Evaluation Phase B: Chip Actions
  let players = list.map(players, fn(p) {
    let assert option.Some(player.TurnResult(_, pot, _)) = p.turn_result as "No turn result found"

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
    let moth_wins = get_neighbours(players, p)
      |> list.count(fn(neighbour) {
        let assert option.Some(player.TurnResult(_, neighbour_pot, _)) = neighbour.turn_result
        list.count(neighbour_pot, fn(neighbour_chip) { neighbour_chip == qs.Hawkmoth }) < hawkmoths
      })

    // This is such idiotic syntax. Fighting the language again.
    let extra_rubies = spider_rubies + case ghost_breaths {
      2 -> 1
      _ -> 0
    } + case moth_wins {
      2 -> 1
      _ -> 0
    }

    let extra_points = case ghost_breaths {
      0 -> 0
      1 | 2 -> 1
      _ -> 2
    }

    let extra_droplet = case ghost_breaths {
      g if g > 2 -> 1
      _ -> 0
    } + case moth_wins {
      m if m > 0 -> 1
      _ -> 0
    }

    player.Player(..p, rubies: p.rubies + extra_rubies, victory_points: p.victory_points + extra_points, droplet: p.droplet + extra_droplet)
  })

  // Evaluation Phase C, D, E: Rubies, Victory Points, Buy Chips
  let players = list.map(players, fn(p) {
    let assert option.Some(player.TurnResult(position, _, exploded)) = p.turn_result as "No turn result found"
    let #(rubies, points, score) = board_scores(position)
    let new_chips = buy_new_ingredients(p, score)

    // TODO if exploded, don't do both VP and chip purchase

    player.Player(..p, rubies: p.rubies + rubies, victory_points: p.victory_points + points, ingredients: list.append(p.ingredients, new_chips))
  })

  case game {
    Game(9, ..) -> qs.GameResult
    _ -> run_game(Game(game.turn + 1, players))
  }
}

fn get_neighbours(players: List(player.Player), this: player.Player) -> List(player.Player) {
  assert list.length(players) == num_players as "Only 4-player games are supported"

  let left_idx = { this.seat + num_players - 1 } % num_players
  let right_idx = { this.seat + 1 } % num_players

  let neighbours = players |> list.filter(fn(p) { p.seat == left_idx || p.seat == right_idx })
  assert list.length(neighbours) == 2 // XXX remove asserts once this is tested
  neighbours
}

fn assign_rat_tails(players: List(player.Player)) -> List(player.Player) {
  let highest_points = players
    |> list.map(fn(p) { p.victory_points })
    |> list.max(int.compare)
    |> result.unwrap(0)

  // io.println("Highest point total is " <> int.to_string(highest_points))

  let rat_tail_positions = rat_tail_positions(highest_points, initial_rat_tails)

  list.map(players, fn(p) {
    let rat_tails = rat_tail_positions
      |> list.count(fn(i) { i >= p.victory_points && i < highest_points })

    // io.println("Player " <> int.to_string(p.seat) <> " has points " <> int.to_string(p.victory_points) <> ", awarding " <> int.to_string(rat_tails) <> " rat tail(s)")

    player.Player(..p, rat_tails: rat_tails)
  })
}

// Given a highest point total, get the positions on the infinite scoring track with rat tails
fn rat_tail_positions(highest_points: Int, accumulator: List(Int)) -> List(Int) {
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

// Main "Potion Phase" function, to be called from main exactly once per player per turn
// This can return a modified player, as chip actions can influence chips, score, rubies, etc.
// Return value: (player, bag, pot, exploded)
fn prepare_potion(turn: Int, player: player.Player, bag: List(qs.Chip), pot: List(qs.Chip), bombs: Int)
  -> #(player.Player, List(qs.Chip), List(qs.Chip), Bool) {
  // Invariant: pot has not exploded whenever prepare_potion is called
  // Pots are built up in reverse order for ease of list manipulation

  case player.strategy.pick_chip(turn, bag, pot, bombs) {
    False -> #(player, bag, list.reverse(pot), False)
    True -> {
      // Pick a new chip from the (shuffled) bag
      case list.shuffle(bag) {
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

          let #(new_bag, new_pot, new_bombs) = evaluate_chip(player, chip, rest_of_bag, pot, bombs)

          case new_bombs {
            x if x > bomb_threshold -> #(player, new_bag, list.reverse(new_pot), True)
            _ -> prepare_potion(turn, player, new_bag, new_pot, new_bombs)
          }
        }
        [] -> #(player, bag, list.reverse(pot), False)
      }
    }
  }
}

// Return value: (bag, pot, bombs)
// This is called when we have removed a chip from the bag and not yet placed it in the pot.
// No bomb threshold calculations happen here.
fn evaluate_chip(player: player.Player, chip: qs.Chip, bag: List(qs.Chip), pot: List(qs.Chip), bombs: Int)
  -> #(List(qs.Chip), List(qs.Chip), Int) {
  // TODO: strategy should be able to decide not to take chip actions once placed

  case chip {
    qs.CherryBomb(value) -> #(bag, [chip, ..pot], bombs + value)
    qs.CrowSkull(value) -> {
      // TODO decide based on strategy (including choosing none) instead of just picking first
      // e.g. ExplosiveInvestor might consider taking cherry bombs? ...or maybe not from a crow skull.
      case list.take(bag, value) {
        [qs.CherryBomb(_val), ..] -> #(list.shuffle([chip, ..bag]), pot, bombs)
        // Fighting the language a bit here, we need to get the remaining ingredients minus this crowskull
        // TODO do we need to test whether a recursive crow skull causes an explosion and we need to break?
        [new_chip, ..] -> evaluate_chip(player, new_chip, remove_first_matching(bag, fn(cmp) { cmp == new_chip }), [chip, ..pot], bombs)
        [] -> #(bag, [chip, ..pot], bombs)
      }
    }
    qs.Mandrake(_value) -> {
      case pot {
        [qs.CherryBomb(bomb_value) as bomb_chip, ..rest_of_pot] -> #(list.shuffle([bomb_chip, ..bag]), [chip, ..rest_of_pot], bombs - bomb_value)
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

fn roll_bonus_die() -> qs.BonusDie {
  // Possibly syntax overkill, sue me
  [qs.BonusVP(1), qs.BonusVP(2), qs.BonusRuby, qs.BonusDroplet, qs.BonusPumpkin]
    |> list.shuffle
    |> list.first
    |> result.unwrap(qs.BonusPumpkin)
}

fn buy_new_ingredients(player: player.Player, score: Int) -> List(qs.Chip) {
  [] // TODO implement this according to strategy
}

// Return value: rubies, victory points, score
fn board_scores(position: Int) -> #(Int, Int, Int) {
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
