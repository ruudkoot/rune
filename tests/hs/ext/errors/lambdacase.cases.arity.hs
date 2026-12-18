-- LambdaCase: every alternative of a `\cases` has as many patterns; GHC
-- 9.4.7 refuses this too.
module Main (main) where

g :: Int -> Int -> Int
g = \cases
  0 _ -> 0
  n -> n

main :: IO ()
main = print (g 1 2)
