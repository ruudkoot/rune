{-# LANGUAGE Haskell2010, NoBlockArguments #-}
-- BlockArguments on by -X, off by the header, the last step.
module Main (main) where

main :: IO ()
main = mapM_ print do [1, 2 :: Int]
