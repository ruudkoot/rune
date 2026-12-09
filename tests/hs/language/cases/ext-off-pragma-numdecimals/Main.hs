{-# LANGUAGE Haskell2010, NoNumDecimals #-}
-- NumDecimals on by -X, off by the header, the last step: `1e3` is a floating
-- literal, defaulted to Double.
module Main (main) where

main :: IO ()
main = print 1e3
