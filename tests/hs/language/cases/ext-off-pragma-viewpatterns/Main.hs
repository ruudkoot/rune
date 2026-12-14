{-# LANGUAGE Haskell2010, NoViewPatterns #-}
-- ViewPatterns on by -X, off by the header, the last step.
module Main (main) where

f :: Int -> Int
f (negate -> x) = x

main :: IO ()
main = print (f 1)
