-- Without ParallelListComp a comprehension has one list of qualifiers (3.11).
-- GHC 9.4.7 refuses it too.
module Main (main) where

main :: IO ()
main = print [(x, y) | x <- "ab" | y <- [1, 2 :: Int]]
