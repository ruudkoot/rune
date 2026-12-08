{-# LANGUAGE OverloadedStrings #-}
-- a string pattern is compared by `==`: at a type of no Eq, refused
module Main where
import Data.String (IsString (..))
newtype N = N String
instance IsString N where
  fromString = N
f :: N -> Bool
f "x" = True
f _ = False
main :: IO ()
main = print (f "y")
