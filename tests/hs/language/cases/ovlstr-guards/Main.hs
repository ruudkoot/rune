{-# LANGUAGE OverloadedStrings #-}
-- string literals in pattern guards (2010's, the roadmap's M8) under
-- OverloadedStrings: at a newtype of IsString's and at String, as GHC
module Main where
import Data.String

newtype Name = Name String deriving (Eq, Show)
instance IsString Name where fromString = Name

greet :: Name -> String
greet n
  | "alice" <- n = "hello you"
  | Name s <- n, "x" <- s = "x!"
  | otherwise = "hello other"

classify :: String -> Int
classify s | "ab" <- s = 1
           | 'c' : _ <- s = 2
           | otherwise = 0

pick x | "b" <- x = True
       | otherwise = False

main :: IO ()
main = do
  putStrLn (greet "alice")
  putStrLn (greet (Name "x"))
  putStrLn (greet "bob")
  print (classify "ab", classify "cd", classify "zz")
  print (pick ("b" :: Name), pick ("a" :: String))
