{-# LANGUAGE Haskell2010, NoBangPatterns #-}
-- BangPatterns on by -X, off by the header, the last step.
module Main (main) where

main :: IO ()
main = print ((\ !x -> x) (1 :: Int))
