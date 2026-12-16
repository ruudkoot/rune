-- NumDecimals off (D36's probe, X1's numdec.hs): `1e3` and `2.0` are
-- floating literals (2.5), of Fractional (3.2), defaulted to Double,
-- (1000.0,2.0); NumDecimals makes each an integer literal of Num, as its
-- value is an integer, both defaulted to Integer, (1000,2)
-- (numdecimals.on).
-- GHC 9.4.7 prints the same.
module Main (main) where

main :: IO ()
main = print (1e3, 2.0)
