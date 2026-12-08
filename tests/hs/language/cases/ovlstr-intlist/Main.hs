{-# LANGUAGE OverloadedStrings, FlexibleInstances #-}
-- an instance of IsString at another list type is accepted, and a use of
-- it refused: IsString at a list has Char elements (rhc's rule), where GHC
-- refuses the use as overlapping base's instance at [a]
module Main where
import Data.String (IsString (..))
instance IsString [Int] where
  fromString = map fromEnum
main :: IO ()
main = print ("ab" :: [Int])
