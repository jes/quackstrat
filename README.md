# Quackstrat

Simulator for the [Quacks of Quedlinburg](https://en.wikipedia.org/wiki/The_Quacks_of_Quedlinburg) board game to test different strategies.

Inspiration for strategies from experience with the game and some external sources:
* [Tales from the Table](https://talesfromtable.com/potion-perfection-three-winning-strategies-for-the-quacks-of-quedlinburg/)

```sh
gleam run
```

## Assumptions & Limitations

To be revised as more is implemented.

* 4 player game only
* Chips from Set 1 ingredient books only
* No flipped player mat ("test tube" mode)
* No fortune teller cards in play
* No final-round simultaneous turns
* Players currently can't see each other
* The bank of chips is considered infinite
* A strategy failure mode is to crash the sim
  * Could punish the player for making invalid choices instead?
