{-# LANGUAGE Haskell2010, NoEmptyCase #-}
-- EmptyCase on by -X, off by the header, the last step.
module Main (main) where

data Void

absurd :: Void -> a
absurd v = case v of {}

main :: IO ()
main = print (length [absurd undefined :: Int])
