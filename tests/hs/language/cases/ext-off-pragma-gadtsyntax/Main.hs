{-# LANGUAGE Haskell2010, NoGADTSyntax #-}
-- GADTSyntax on by -X, off by the header, the last step.
module Main (main) where

data T a where
  C :: a -> T a

main :: IO ()
main = case C () of C u -> print u
