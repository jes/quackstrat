import quackstrat

import gleeunit

import gleam/int
import gleam/list

pub fn main() -> Nil {
  gleeunit.main()
}

pub fn rat_tails_test() {
  // Test cases: #(this_points, highest_points, expected)
  let rat_tail_tests = [
    #(0, 0, 0),
    #(0, 1, 0),
    #(0, 2, 1),
    #(2, 2, 0),
    #(0, 13, 5),
    #(0, 14, 5),
    #(0, 15, 6),
    #(9, 27, 9),
    #(10, 27, 9),
    #(11, 27, 8),
    #(45, 50, 2),
    #(45, 51, 2),
    #(45, 52, 3),
  ]

  rat_tail_tests |> list.each(fn(rtt) {
    let #(this, highest, exp) = rtt
    let rat_tail_positions = quackstrat.rat_tail_positions(highest, quackstrat.initial_rat_tails)
    let got = quackstrat.calculate_rat_tails(rat_tail_positions, highest, this)
    assert got == exp as {
      "Expected " <> int.to_string(exp) <> " rat tail(s) for player with " <> int.to_string(this)
      <> " point(s) (against " <> int.to_string(highest) <> " highest); got " <> int.to_string(got)
    }
  })
}
