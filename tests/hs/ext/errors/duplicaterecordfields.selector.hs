-- DuplicateRecordFields: a field of one name in two types is two
-- selectors, and the name alone in an expression is ambiguous. GHC 9.4.7
-- refuses it too.
module Main (main) where

data Person = Person { name :: String }
data Pet = Pet { name :: String }

main :: IO ()
main = putStrLn (name (Person "Alice"))
