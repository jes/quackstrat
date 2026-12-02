import gleam/dict
import gleam/int
import gleam/io
import gleam/list
import gleam/string

import prng/random

pub type GameResult {
  GameResult(
    standings: List(#(String, Int, List(Chip))),
    winner_points: Int,
    winner_seat: Int,
    winner_strategy: String,
  )
}

pub type PublicState {
  PublicState(
    seat: Int,
    latest_purchases: List(Chip),
    current_pot: List(Chip),
    current_score: Int,
    exploded: Bool,
    victory_points: Int,
    rubies: Int,
    flask_full: Bool,
    droplet: Int,
    rat_tails: Int,
  )
}

pub type BonusDie {
  BonusVP(value: Int)
  BonusRuby
  BonusDroplet
  BonusPumpkin
}

pub type RubyAction {
  MoveDroplet
  RefillFlask
}

// Using Set 1 only to start, maybe extend to others later
// Note: Toadstools that are advanced by pumpkins have an updated Value
// e.g. a Toadstool(2) placed after a pumpkin becomes a Toadstool(3) in the pot
// This doesn't affect the chip in the player's list of ingredients.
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

// Seeded shuffle for testing purposes
const fixed_rand = False
const prng_seed = 42
pub fn random(max: Int) -> Int {
  case fixed_rand {
    False -> int.random(max)
    True -> {
      let #(rand_int, _next_seed) = random.int(0, max - 1)
        |> random.step(random.new_seed(prng_seed))
      rand_int
    }
  }
}
pub fn shuffle(input: List(a)) -> List(a) {
  case fixed_rand {
    False -> list.shuffle(input)
    True -> {
      let #(shuffled, _next_seed) = random.shuffle(input)
        |> random.step(random.new_seed(prng_seed))
      shuffled
    }
  }
}

// Debug output for testing purposes
const debug_output = False
pub fn debug(text: String) {
  case debug_output {
    True -> { io.println(text) }
    False -> Nil
  }
}
pub fn debug_value(thing) {
  case debug_output {
    True -> { io.println(string.inspect(thing)) }
    False -> Nil
  }
}

pub fn calculate_bombs(pot: List(Chip)) -> Int {
  pot |> list.fold(0, fn(acc, chip) {
    case chip {
      CherryBomb(value) -> acc + value
      _ -> acc
    }
  })
}

pub fn available_chip_costs(turn: Int) -> dict.Dict(Chip, Int) {
  let chip_costs = case turn {
    1 -> chips_turn1
    2 -> chips_turn2
    _ -> chips_all
  }
  dict.from_list(chip_costs)
}

const chips_turn1 = [
  #(Pumpkin, 3),
  #(GardenSpider(1), 4),
  #(CrowSkull(1), 5),
  #(Toadstool(1), 6),
  #(GardenSpider(2), 8),
  #(CrowSkull(2), 10),
  #(Toadstool(2), 10),
  #(Hawkmoth, 10),
  #(GardenSpider(4), 14),
  #(Toadstool(4), 16),
  #(CrowSkull(4), 19),
]

const chips_turn2 = [
  #(Pumpkin, 3),
  #(GardenSpider(1), 4),
  #(CrowSkull(1), 5),
  #(Toadstool(1), 6),
  #(GardenSpider(2), 8),
  #(Mandrake(1), 8),
  #(CrowSkull(2), 10),
  #(Toadstool(2), 10),
  #(Hawkmoth, 10),
  #(Mandrake(2), 12),
  #(GardenSpider(4), 14),
  #(Toadstool(4), 16),
  #(Mandrake(4), 18),
  #(CrowSkull(4), 19),
]

const chips_all = [
  #(Pumpkin, 3),
  #(GardenSpider(1), 4),
  #(CrowSkull(1), 5),
  #(Toadstool(1), 6),
  #(GardenSpider(2), 8),
  #(Mandrake(1), 8),
  #(GhostBreath, 9),
  #(CrowSkull(2), 10),
  #(Toadstool(2), 10),
  #(Hawkmoth, 10),
  #(Mandrake(2), 12),
  #(GardenSpider(4), 14),
  #(Toadstool(4), 16),
  #(Mandrake(4), 18),
  #(CrowSkull(4), 19),
]

// Return value: rubies, victory points, score
// TODO instruct users that they can use functions like this, particularly in pick_chip
pub fn board_scores(position: Int) -> #(Int, Int, Int) {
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
