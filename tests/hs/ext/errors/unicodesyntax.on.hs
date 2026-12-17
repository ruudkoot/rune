-- UnicodeSyntax on (D36's probe, X1's unisyn.hs): `→` is the arrow `->`,
-- reserved, so it no longer names the operator that 2.4 lets it name
-- (unicodesyntax.off in tests/hs/ext/lang).
-- GHC 9.4.7 refuses it too.
module Main where

(→) :: Int -> Int -> Int
a → b = a + b

main :: IO ()
main = print (1 → 2)
