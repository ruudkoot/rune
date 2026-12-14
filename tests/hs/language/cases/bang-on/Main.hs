{-# LANGUAGE BangPatterns #-}
-- X1's probe under BangPatterns: `!b` with a space before it and none after
-- it is a bang pattern (GHC's proposal 229), so `a !b = a + b` defines a
-- function `a`, and the signature of `!` has no binding, as GHC refuses it
-- ("Illegal bang-pattern" even without the name, X1-notes.md)
module Main where
(!) :: Int -> Int -> Int
a !b = a + b
main :: IO ()
main = print (1 ! 2)
