-- NegativeLiterals on (D36's probe, X1's neglit.hs): `-1` after a space is
-- one literal, so `n -1` applies `n`, an Int, to it, where 3.4 makes it
-- `n - 1` (negativeliterals.off in tests/hs/ext/lang).
-- GHC 9.4.7 refuses it too.
module Main (main) where

n :: Int
n = 5

main :: IO ()
main = print (n -1)
