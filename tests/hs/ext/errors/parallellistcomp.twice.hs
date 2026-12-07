-- ParallelListComp: the branches bind distinct variables; GHC 9.4.7
-- refuses this too ("Duplicate binding in parallel list comprehension").
module Main (main) where

main :: IO ()
main = print [x | x <- "ab" | x <- "cd"]
