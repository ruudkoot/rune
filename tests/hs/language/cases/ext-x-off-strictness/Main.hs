-- BangPatterns, Strict and StrictData on, then off, by -X: the last steps
-- win, so `a !b` defines the operator `!` (3), g's argument is lazy (1)
-- and so is T's field (2).
module Main (main) where

data T = T Int

(!) :: Int -> Int -> Int
a !b = a + b

g :: Int -> Int
g _ = 1

f :: T -> Int
f (T _) = 2

main :: IO ()
main = print (1 ! 2, g undefined, f (T undefined))
