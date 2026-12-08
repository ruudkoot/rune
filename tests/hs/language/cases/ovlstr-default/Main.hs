{-# LANGUAGE OverloadedStrings #-}
-- under OverloadedStrings a `default` may name an instance of IsString
-- (GHC's rule): the literal's type is T, the number's Integer
module Main where
import Data.String (IsString (..))
newtype T = T String deriving Show
instance IsString T where
  fromString = T . reverse
default (Integer, T)
main :: IO ()
main = do
  print "abc"
  print 1
