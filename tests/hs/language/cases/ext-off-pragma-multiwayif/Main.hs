{-# LANGUAGE Haskell2010, NoMultiWayIf #-}
-- MultiWayIf on by -X, off by the header, the last step.
module Main (main) where

main :: IO ()
main = putStrLn (if | 1 > (0 :: Int) -> "yes" | otherwise -> "no")
