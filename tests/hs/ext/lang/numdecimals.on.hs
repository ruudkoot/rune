-- NumDecimals on (D36's probe, X1's numdec.hs): a floating literal whose
-- value is an integer is an integer literal, of Num, so `1e3` and `2.0`
-- default to Integer, (1000,2), where 2.5 and 3.2 make both Fractional
-- (numdecimals.off).
-- GHC 9.4.7 prints the same.
module Main (main) where

main :: IO ()
main = print (1e3, 2.0)
