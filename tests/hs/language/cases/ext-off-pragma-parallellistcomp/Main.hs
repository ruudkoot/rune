{-# LANGUAGE Haskell2010, NoParallelListComp #-}
-- ParallelListComp on by -X, off by the header, the last step.
module Main (main) where

main :: IO ()
main = print [(a, b) | a <- "ab" | b <- [1 :: Int ..]]
