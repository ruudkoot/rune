-- TypeOperators: a constructor declared infix between types that hold an
-- operator of their own, unparenthesised, is ambiguous, and refused, as
-- GHC 9.4.7 refuses it (its type_operators.rst).
module Main (main) where

type a :+: b = Either a b
data X = Int :+: Bool :+: Char

main :: IO ()
main = return ()
