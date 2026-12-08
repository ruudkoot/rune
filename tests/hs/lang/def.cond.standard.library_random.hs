-- Report 4.3.4: a class of Haskell 98's standard library takes part: randomR (1, 6) needs (Random a, Num a), and with
-- >= 1 Ord a, and defaults to Integer, Random being 98's library's (the haskell2010 roadmap's D20: the standard
-- classes are the program's library's).
module Main (main) where

import Random

main :: IO ()
main = print (fst (randomR (1, 6) (mkStdGen 42)) >= 1)
