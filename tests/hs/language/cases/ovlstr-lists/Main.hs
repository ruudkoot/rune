{-# LANGUAGE OverloadedStrings #-}
-- IsString at a list has Char elements (rhc's rule, base's
-- `instance (a ~ Char) => IsString [a]`): with 2010's list functions each
-- literal is a String. GHC refuses the first (E5's P18j), its length being
-- Foldable's, not 2010's
module Main where
main :: IO ()
main = do
  print (length "abc")
  print ("a" ++ "b")
  print (null "x")
  print (reverse "abc", words "a b", map succ "HAL")
