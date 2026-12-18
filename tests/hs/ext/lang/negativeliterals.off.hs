-- NegativeLiterals off (D36's probe, X1's neglit.hs): `n -1` is `n - 1`
-- (3.4: `-` with an operand on its left is subtraction), 4;
-- NegativeLiterals reads `-1` as one literal, so `n -1` applies `n` to it
-- and is refused (negativeliterals.on in tests/hs/ext/errors).
-- GHC 9.4.7 prints the same.
module Main (main) where

n :: Int
n = 5

main :: IO ()
main = print (n -1)
