-- NumDecimals: an exponent past 100 keeps the literal fractional (GHC's
-- bound, against literals that would fill the memory), and Integer is not
-- Fractional.
-- GHC 9.4.7 refuses it too, "No instance for (Fractional Integer)".
module Main (main) where

main :: IO ()
main = print (1e101 :: Integer)
