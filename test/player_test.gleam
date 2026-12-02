import player
import qs
import strategy

import gleeunit

import gleam/int
import gleam/json
import gleam/list
import gleam/option
import gleam/order
import gleam/string

pub fn main() -> Nil {
  gleeunit.main()
}

fn get_test_strategy() {
  strategy.Strategy(
    title: "Test",
    pick_chip: fn(_turn, _store, _ctx) { #(json.null(), True) },
    use_flask: fn(_turn, _store, _ctx) { #(json.null(), True) },
    ruby_actions: fn(_turn, _store, _ctx) { #(json.null(), []) },
    exploded_take_points: fn(_turn, _store, _ctx) { #(json.null(), True) },
    buy_ingredients: fn(_turn, _store, _ctx, _coins) { #(json.null(), []) },
    select_crowskull_chip: fn(_turn, _store, _ctx, _selection) { #(json.null(), option.None) },
    take_chip_action: fn(_turn, _store, _ctx, _chip) { #(json.null(), True) },
  )
}

fn get_test_context() {
  strategy.DecisionCtx(0, [], [], 0, 0, False, 0, 0, [])
}

// Test that a cherry bomb increases bomb count
pub fn evaluate_cherry_bomb_test() {
  let orig_bag = [qs.Pumpkin, qs.GardenSpider(1)]
  let orig_pot = [qs.CherryBomb(2)]
  let orig_progress = player.TurnProgress(orig_bag, orig_pot)

  let new_bag = [qs.Pumpkin, qs.GardenSpider(1)]
  let new_pot = [qs.CherryBomb(3), qs.CherryBomb(2)]
  let new_progress = player.TurnProgress(new_bag, new_pot)

  let got = player.evaluate_chip(1, json.null(), get_test_context(), get_test_strategy(), qs.CherryBomb(3), orig_progress)
  let #(_store, got_progress) = got
  assert got_progress == new_progress as "Picking a cherry bomb increases bombs in pot"

  let orig_bombs = 2
  let new_bombs = 5
  assert qs.calculate_bombs(orig_progress.pot) == orig_bombs
  assert qs.calculate_bombs(new_progress.pot) == new_bombs
}

// Test crow skull recursive behaviour
pub fn evaluate_crow_skull_test() {
  // Define a strategy to prefer crow skulls over anything else
  let default_strategy = get_test_strategy()
  let recursive_strategy = strategy.Strategy(..default_strategy, select_crowskull_chip: fn(_turn, store, _ctx, chips) {
    let selection = chips |> list.sort(fn(a, b) {
      case a, b {
        qs.CrowSkull(x), qs.CrowSkull(y) -> int.compare(y, x)
        qs.CrowSkull(_), _ -> order.Lt
        _, qs.CrowSkull(_) -> order.Gt
        _, _ -> order.Eq
    }}) |> list.first()
    case selection {
      Ok(chip) -> #(store, option.Some(chip))
      _ -> #(store, option.None)
    }
  })

  let orig_bag = [qs.CrowSkull(1), qs.CrowSkull(4), qs.CrowSkull(2), qs.CrowSkull(2)]
  let orig_pot = []
  let orig_progress = player.TurnProgress(orig_bag, orig_pot)

  let new_bag = []
  let new_pot = [qs.CrowSkull(1), qs.CrowSkull(2), qs.CrowSkull(2), qs.CrowSkull(4), qs.CrowSkull(2)]
  let new_progress = player.TurnProgress(new_bag, new_pot)

  let got = player.evaluate_chip(1, json.null(), get_test_context(), recursive_strategy, qs.CrowSkull(2), orig_progress)
  let #(_store, got_progress) = got
  assert got_progress == new_progress as "Recursive crow skulls can empty a bag in a single pick"
}

// Test mandrake behaviour (return cherry bomb to the bag)
pub fn evaluate_mandrake_bomb_test() {
  let orig_bag = [qs.Pumpkin, qs.GardenSpider(1)]
  let orig_pot = [qs.CherryBomb(2), qs.CherryBomb(1)]
  let orig_progress = player.TurnProgress(orig_bag, orig_pot)

  let new_bag = [qs.CherryBomb(2), qs.Pumpkin, qs.GardenSpider(1)]
  let new_pot = [qs.Mandrake(1), qs.CherryBomb(1)]
  let new_progress = player.TurnProgress(new_bag, new_pot)

  // Need to order the returned bag, which will have been shuffled
  let got = player.evaluate_chip(1, json.null(), get_test_context(), get_test_strategy(), qs.Mandrake(1), orig_progress)
  let #(_store, got_progress) = got
  assert #(list.sort(got_progress.bag, cmp), got_progress.pot) == #(list.sort(new_progress.bag, cmp), new_progress.pot)
    as "Picking a mandrake returns a cherry bomb"

  let orig_bombs = 3
  let new_bombs = 1
  assert qs.calculate_bombs(orig_progress.pot) == orig_bombs
  assert qs.calculate_bombs(new_progress.pot) == new_bombs
}

// Test mandrake behaviour (don't return non-cherry-bomb to the bag)
pub fn evaluate_mandrake_nobomb_test() {
  let orig_bag = [qs.Pumpkin, qs.GardenSpider(1)]
  let orig_pot = [qs.GardenSpider(2), qs.CherryBomb(1)]
  let orig_progress = player.TurnProgress(orig_bag, orig_pot)

  let new_bag = [qs.Pumpkin, qs.GardenSpider(1)]
  let new_pot = [qs.Mandrake(1), qs.GardenSpider(2), qs.CherryBomb(1)]
  let new_progress = player.TurnProgress(new_bag, new_pot)

  // Need to order the returned bag, which will have been shuffled
  let got = player.evaluate_chip(1, json.null(), get_test_context(), get_test_strategy(), qs.Mandrake(1), orig_progress)
  let #(_store, got_progress) = got
  assert got_progress == new_progress as "Picking a mandrake doesn't return a non-cherry-bomb"
}

// Test mandrake behaviour but with chip actions declined
pub fn evaluate_mandrake_no_chip_action_test() {
  let orig_bag = [qs.Pumpkin, qs.GardenSpider(1)]
  let orig_pot = [qs.CherryBomb(2), qs.CherryBomb(1)]
  let orig_progress = player.TurnProgress(orig_bag, orig_pot)

  let new_bag = [qs.Pumpkin, qs.GardenSpider(1)]
  let new_pot = [qs.Mandrake(1), qs.CherryBomb(2), qs.CherryBomb(1)]
  let new_progress = player.TurnProgress(new_bag, new_pot)

  let strategy_noaction = strategy.Strategy(..get_test_strategy(),
    take_chip_action: fn(_turn, _store, _ctx, _chip) { #(json.null(), False) })

  // Need to order the returned bag, which will have been shuffled
  let got = player.evaluate_chip(1, json.null(), get_test_context(), strategy_noaction, qs.Mandrake(1), orig_progress)
  let #(_store, got_progress) = got
  assert got_progress == new_progress as "Picking a mandrake with no action does nothing"
}

// Quick and dirty lexicographical ordering for arbitrary objects
fn cmp(a, b) -> order.Order {
  string.compare(string.inspect(a), string.inspect(b))
}
