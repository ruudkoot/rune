-- X1's probe (results/E6/X1-probes/bang2.hs) without BangPatterns: `1 !2`
-- applies the operator `!` (3)
module Main where
(!) :: Int -> Int -> Int
a ! b = a + b
main :: IO ()
main = print (1 !2)
