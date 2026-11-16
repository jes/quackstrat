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
// * ingredients = list of all chips carried from one round to the next
// * bag = list of chips that are currently in the player's hand (not the pot)
//
// * points = victory points, around the central tracker
// * score = round result that can be spent on new ingredient chips

pub type Game {
  Game(round: Int, players: List(Player))
}

pub type Player {
  Player(seat: Int, strategy: Strategy, ingredients: List(Chip), victory_points: Int, rubies: Int, flask_full: Bool, droplet: Int, rat_tails: Int, round_result: option.Option(RoundResult))
}

pub type RoundResult {
  RoundResult(position: Int, pot: List(Chip), exploded: Bool)
}

pub type GameResult {
  GameResult // TODO
}

type BonusDie {
  BonusVP(value: Int)
  BonusRuby
  BonusDroplet
  BonusPumpkin
}

// Places where strategy matters:
// * Do they draw another chip?
// * Do they use flask?
// * If exploded, do they take VP or buy chips?
// * Do they spend rubies to advance droplet or refill flask?
pub type Strategy {
  ExplosiveInvestor // Explode early game
  BalancedBrewer // Max value variety
  SoupChef // Pumpkins & Toadstools
  Ornithologist // Maximise Crow Skulls
  Assassin // Compete for Hawkmoths
  Gardener // Maximise Mandrakes
  Jeweller // Spiders & Ghost Breaths
}

// Using Set 1 only to start, maybe extend to others later
pub type Chip {
  CherryBomb(value: Int)
  Pumpkin
  CrowSkull(value: Int)
  Toadstool(value: Int)
  Mandrake(value: Int)
  Hawkmoth
  GardenSpider(value: Int)
  GhostBreath
}

pub fn main() -> Nil {
  let players = list.index_map([ExplosiveInvestor, BalancedBrewer, SoupChef, Ornithologist], fn(strategy, seat) {
    Player(
      seat: seat,
      strategy: strategy,
      ingredients: get_starting_ingredients(),
      victory_points: 0,
      rubies: 0,
      flask_full: True,
      droplet: 0,
      rat_tails: 0,
      round_result: option.None,
    )
  })

  let game = Game(1, players)
  run_game(game)

  Nil
}

fn run_game(game: Game) -> GameResult {
  io.println("")
  io.println("Running stage " <> int.to_string(game.round))

  // Give players rat tails from stage 2 onwards
  let players = case game.round {
    1 -> game.players
    _ -> assign_rat_tails(game.players)
  }

  let players = list.map(players, fn(p) {
    // Potions Phase
    let #(player, bag, pot, exploded) = prepare_potion(p, list.shuffle(p.ingredients), [], 0)
    io.println("Player " <> int.to_string(p.seat) <> " explosion: " <> bool.to_string(exploded))

    // TODO have we recorded whether the flask has been used on the player object anywhere?

    // Evaluation Phase starts
    let round_position = list.fold(pot, 0, fn(position, chip) {
      case chip {
        CherryBomb(v) -> position + v
        Pumpkin -> position + 1
        CrowSkull(v) -> position + v
        Toadstool(v) -> position + v
        Mandrake(v) -> position + v
        Hawkmoth -> position + 1 // TODO
        GardenSpider(v) -> position + v // TODO
        GhostBreath -> position + 1 // TODO
      }
    })
    Player(..player, round_result: option.Some(RoundResult(round_position, pot, exploded)))
  })

  // Evaluation Phase A: Bonus Die
  let highest_eligible_position = players
    |> list.filter_map(fn(p) {
      case p.round_result {
        option.Some(RoundResult(position, _, False)) -> Ok(position)
        _ -> Error(Nil)
      }
    })
    |> list.max(int.compare)
    |> result.unwrap(0)

  let players = list.map(players, fn(p) {
    let bonus_die = case p.round_result {
      option.Some(RoundResult(position, _, False)) if position == highest_eligible_position -> {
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
          BonusVP(value) -> Player(..p, victory_points: p.victory_points + value)
          BonusRuby -> Player(..p, rubies: p.rubies + 1)
          BonusDroplet -> Player(..p, droplet: p.droplet + 1)
          BonusPumpkin -> Player(..p, ingredients: [Pumpkin, ..p.ingredients])
        }
      }
      False -> p
    }
  })

  // Evaluation Phase B: Chip Actions
  let players = list.map(players, fn(p) {
    let assert option.Some(RoundResult(_, pot, _)) = p.round_result as "No round result found"

    // Tally bonuses from Spiders, Ghosts and Moths
    let spider_rubies = pot
      |> list.reverse
      |> list.take(2)
      |> list.count(fn(chip) {
        case chip {
          GardenSpider(_) -> True
          _ -> False
        }
      })

    let ghost_breaths = pot
      |> list.count(fn(chip) { chip == GhostBreath })

    let hawkmoths = pot
      |> list.count(fn(chip) { chip == Hawkmoth })
    let moth_wins = get_neighbours(players, p)
      |> list.count(fn(neighbour) {
        let assert option.Some(RoundResult(_, neighbour_pot, _)) = neighbour.round_result
        list.count(neighbour_pot, fn(neighbour_chip) { neighbour_chip == Hawkmoth }) < hawkmoths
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

    Player(..p, rubies: p.rubies + extra_rubies, victory_points: p.victory_points + extra_points, droplet: p.droplet + extra_droplet)
  })

  // Evaluation Phase C, D, E: Rubies, Victory Points, Buy Chips
  let players = list.map(players, fn(p) {
    let assert option.Some(RoundResult(position, _, exploded)) = p.round_result as "No round result found"
    let #(rubies, points, score) = board_scores(position)
    let new_chips = buy_new_ingredients(p, score)

    // TODO if exploded, don't do both VP and chip purchase

    Player(..p, rubies: p.rubies + rubies, victory_points: p.victory_points + points, ingredients: list.append(p.ingredients, new_chips))
  })

  case game {
    Game(9, ..) -> GameResult
    _ -> run_game(Game(game.round + 1, players))
  }
}

fn get_neighbours(players: List(Player), this: Player) -> List(Player) {
  assert list.length(players) == num_players as "Only 4-player games are supported"

  let left_idx = { this.seat + num_players - 1 } % num_players
  let right_idx = { this.seat + 1 } % num_players

  let neighbours = players |> list.filter(fn(p) { p.seat == left_idx || p.seat == right_idx })
  assert list.length(neighbours) == 2 // XXX remove asserts once this is tested
  neighbours
}

fn assign_rat_tails(players: List(Player)) -> List(Player) {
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

    Player(..p, rat_tails: rat_tails)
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

// Main "Potion Phase" function, to be called from main exactly once per player per stage
// This can return a modified player, as chip actions can influence chips, score, rubies, etc.
// Return value: (player, bag, pot, exploded)
fn prepare_potion(player: Player, bag: List(Chip), pot: List(Chip), bombs: Int) -> #(Player, List(Chip), List(Chip), Bool) {
  // Invariant: pot has not exploded whenever prepare_potion is called
  // Pots are built up in reverse order for ease of list manipulation

  case decide_draw_chip(player, bag, pot, bombs) {
    False -> #(player, bag, list.reverse(pot), False)
    True -> {
      // Pick a new chip from the (shuffled) bag
      case list.shuffle(bag) {
        [original_chip, ..rest_of_bag] -> {
          let chip = case original_chip {
            // Some chip logic needs to happen here, e.g. toadstool advancement. Needs to happen here,
            // otherwise the player can't act on the updated information and has an inaccurate pot.
            Toadstool(value) -> {
              case list.count(pot, fn(chip) { chip == Pumpkin }) {
                p if p > 2 -> Toadstool(value + 2)
                p if p > 0 -> Toadstool(value + 1)
                _ -> original_chip
              }
            }
            _ -> original_chip
          }

          let #(new_bag, new_pot, new_bombs) = evaluate_chip(player, chip, rest_of_bag, pot, bombs)

          case new_bombs {
            x if x > bomb_threshold -> #(player, new_bag, list.reverse(new_pot), True)
            _ -> prepare_potion(player, new_bag, new_pot, new_bombs)
          }
        }
        [] -> #(player, bag, list.reverse(pot), False)
      }
    }
  }
}

fn decide_draw_chip(player: Player, bag: List(Chip), pot: List(Chip), bombs: Int) -> Bool {
  // TODO theoretically the player has perfect knowledge of bag contents but not ordering
  // Do we need to take this into account here?
  case player.strategy {
    ExplosiveInvestor -> True
    // TODO do this properly, at the moment it just stops when it gets to a certain number of bombs
    _ -> bombs < 6
  }
}

// Return value: (bag, pot, bombs)
// This is called when we have removed a chip from the bag and not yet placed it in the pot.
// No bomb threshold calculations happen here.
fn evaluate_chip(player: Player, chip: Chip, bag: List(Chip), pot: List(Chip), bombs: Int) -> #(List(Chip), List(Chip), Int) {
  // TODO: strategy should be able to decide not to take chip actions once placed

  case chip {
    CherryBomb(value) -> #(bag, [chip, ..pot], bombs + value)
    CrowSkull(value) -> {
      // TODO decide based on strategy (including choosing none) instead of just picking first
      // e.g. ExplosiveInvestor might consider taking cherry bombs? ...or maybe not from a crow skull.
      case list.take(bag, value) {
        [CherryBomb(_val), ..] -> #(list.shuffle([chip, ..bag]), pot, bombs)
        // Fighting the language a bit here, we need to get the remaining ingredients minus this crowskull
        // TODO do we need to test whether a recursive crow skull causes an explosion and we need to break?
        [new_chip, ..] -> evaluate_chip(player, new_chip, remove_first_matching(bag, fn(cmp) { cmp == new_chip }), [chip, ..pot], bombs)
        [] -> #(bag, [chip, ..pot], bombs)
      }
    }
    Mandrake(_value) -> {
      case pot {
        [CherryBomb(bomb_value) as bomb_chip, ..rest_of_pot] -> #(list.shuffle([bomb_chip, ..bag]), [chip, ..rest_of_pot], bombs - bomb_value)
        _ -> #(bag, [chip, ..pot], bombs)
      }
    }
    _ -> #(bag, [chip, ..pot], bombs)
  }
}

fn remove_first_matching(ingredients: List(Chip), predicate: fn(Chip) -> Bool) -> List(Chip) {
  case ingredients {
    [] -> []
    [first, ..remaining] ->
      case predicate(first) {
        True -> remaining
        False -> [first, ..remove_first_matching(remaining, predicate)]
      }
  }
}

fn get_starting_ingredients() -> List(Chip) {
  list.flatten([[GardenSpider(1), Pumpkin, CherryBomb(3)], list.repeat(CherryBomb(2), 2), list.repeat(CherryBomb(1), 4)])
}

fn roll_bonus_die() -> BonusDie {
  // Possibly syntax overkill, sue me
  [BonusVP(1), BonusVP(2), BonusRuby, BonusDroplet, BonusPumpkin]
    |> list.shuffle
    |> list.first
    |> result.unwrap(BonusPumpkin)
}

fn buy_new_ingredients(player: Player, score: Int) -> List(Chip) {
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
