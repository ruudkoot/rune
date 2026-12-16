-- DuplicateRecordFields: an update whose fields are of two types alike is
-- ambiguous, which GHC tells by a type signature and rhc does not. GHC
-- 9.4.7 refuses it too ("Record update is ambiguous, and requires a type
-- signature").
module Main (main) where

data Person = Person { name :: String } deriving Show
data Pet = Pet { name :: String } deriving Show

main :: IO ()
main = print ((Person "Alice") {name = "Bob"})
