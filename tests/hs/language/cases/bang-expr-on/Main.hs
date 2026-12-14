{-# LANGUAGE BangPatterns #-}
-- X1's probe under BangPatterns: `!2` is a bang, which an expression cannot
-- have, as GHC refuses it ("Bang pattern in expression context: !2")
module Main where
(!) :: Int -> Int -> Int
a ! b = a + b
main :: IO ()
main = print (1 !2)
