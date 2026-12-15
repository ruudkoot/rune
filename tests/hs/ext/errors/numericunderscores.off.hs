-- NumericUnderscores off: `1_000_000` is the literal `1` applied to the
-- variable `_000_000` (2.5's literals have no underscores), which is not in
-- scope.
-- GHC 9.4.7 refuses it too, as it refuses the underscores in every mode.
module Main (main) where

main :: IO ()
main = print (1_000_000 :: Int)
