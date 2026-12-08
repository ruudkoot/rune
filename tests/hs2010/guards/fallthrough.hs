-- A pattern guard's fall-through is bound once and lazily (rule (c)'s `y`, 3.17.3), so it is evaluated only where
-- its guard fails: walk's first guard holds at an even n and falls to the second at an odd one. Evaluated where the
-- guard holds too, each even n would walk down twice, and the count grow as 2^(n/2) (fallthrough.budget).
module Main where

down :: Int -> Maybe Int
down n = if n > 0 then Just (n - 1) else Nothing

walk :: Int -> Int
walk n | Just k <- down n, even n = 1 + walk k
       | n > 0 = 2 + walk (n - 1)
walk _ = 0

main :: IO ()
main = do
  n <- readLn
  print (walk n)
