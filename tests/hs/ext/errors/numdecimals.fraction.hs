-- NumDecimals: `1.5e0` is not integral, so it stays a fractional literal,
-- and Int is not Fractional.
-- GHC 9.4.7 refuses it too, "No instance for (Fractional Int)".
module Main (main) where

main :: IO ()
main = print (1.5e0 :: Int)
