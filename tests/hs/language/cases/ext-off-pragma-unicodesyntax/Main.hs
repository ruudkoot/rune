{-# LANGUAGE Haskell2010, NoUnicodeSyntax #-}
-- UnicodeSyntax on by -X, off by the header, the last step: `→` is a symbol
-- that may name an operator.
module Main (main) where

(→) :: Int -> Int -> Int
a → b = a + b

main :: IO ()
main = print (1 → 2)
