-- DuplicateRecordFields with DisambiguateRecordFields turned off after
-- it: a construction's field of two types is ambiguous. GHC 9.4.7 refuses
-- it too.
module Main (main) where

data Person = Person { name :: String } deriving Show
data Pet = Pet { name :: String } deriving Show

main :: IO ()
main = print (Person {name = "Alice"})
