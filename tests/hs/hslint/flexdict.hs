{-# LANGUAGE Haskell2010, FlexibleInstances #-}
-- The haskell2010 roadmap's M22: the one dictionary of an instance found
-- by matching, at a head not of Haskell 98's shape, which replay reads
-- first: refused by `dict inst` with its fault
module Main (main) where

class Describe a where
  describe :: a -> String

instance Describe [Char] where
  describe s = "the string " ++ s

main :: IO ()
main = putStrLn (describe "x")
