{-# LANGUAGE Haskell2010, NoNumericUnderscores #-}
-- NumericUnderscores on by -X, off by the header, the last step: `1_000` is
-- the literal `1` applied to the variable `_000`, not in scope.
module Main (main) where

main :: IO ()
main = print (1_000 :: Int)
