"""The 52 cards, in the order the model numbers them. A code is what the table hub takes: `As`, `Th`."""

RANKS = '23456789TJQKA'
SUITS = 'cdhs'
CODES = [rank + suit for suit in SUITS for rank in RANKS]
