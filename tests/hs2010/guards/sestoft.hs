-- How a pattern guard meets Sestoft's trees (-O2, D34, D14's C): the clauses' tests are shared across a guard's
-- fall-through (f's second clause does not test `Just` again), and a pattern guard's test of a clause's variable is
-- one of the tree's (h's second clause does not test `Just` again once its guard `Just k <- m` has failed).
module Main where

f :: Maybe Int -> (Int -> Maybe Int) -> Int
f (Just x) g | Just y <- g x, y > 0 = y
f (Just x) _ = x
f Nothing _ = 0

h :: Maybe Int -> Int
h m | Just k <- m = k
h (Just k) = k + 100
h Nothing = -1

main :: IO ()
main = do
  print [f (Just 3) Just, f (Just 3) (const Nothing), f (Just (-3)) Just, f Nothing Just]
  print [h (Just 1), h Nothing]
