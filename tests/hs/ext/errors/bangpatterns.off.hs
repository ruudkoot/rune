-- Without BangPatterns a lambda's pattern cannot begin with `!` (3.3's
-- apat), which 98's lexer reads as an operator.
-- GHC 9.4.7 refuses it too: "Illegal bang-pattern", suggesting BangPatterns.
module Main (main) where

main :: IO ()
main = print ((\ !x -> x) (1 :: Int))
