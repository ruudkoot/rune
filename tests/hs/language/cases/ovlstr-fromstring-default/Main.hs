-- Without OverloadedStrings, defaulting is 4.3.4's: IsString is standard,
-- a class of the 2010 library (D20), but not numeric, and the list is
-- Integer and Double alone, so `print (fromString "abc")` is ambiguous
module Main where
import Data.String
main :: IO ()
main = print (fromString "abc")
