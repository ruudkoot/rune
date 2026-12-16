-- UnicodeSyntax off (D36's probe, X1's unisyn.hs): U+2192, RIGHTWARDS
-- ARROW, is a symbol (2.2's uniSymbol), so `→` may name an operator, 3;
-- UnicodeSyntax reads it as `->`, and the program does not parse
-- (unicodesyntax.on in tests/hs/ext/errors).
-- GHC 9.4.7 prints the same.
module Main (main) where

(→) :: Int -> Int -> Int
a → b = a + b

main :: IO ()
main = print (1 → 2)
