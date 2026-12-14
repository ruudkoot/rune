-- X1's probe (results/E6/X1-probes/bang.hs) without BangPatterns: Haskell
-- 2010 reads `a !b = a + b` as a definition of the operator `!` (3)
module Main where
(!) :: Int -> Int -> Int
a !b = a + b
main :: IO ()
main = print (1 ! 2)
