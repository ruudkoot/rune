-- Data.String without OverloadedStrings: a literal is a String, and a
-- written fromString of a type the context fixes
module Main where
import Data.String
newtype Name = Name String deriving Show
instance IsString Name where
  fromString = Name
main :: IO ()
main = do
  putStrLn (fromString "abc")
  print (fromString "x" :: Name)
