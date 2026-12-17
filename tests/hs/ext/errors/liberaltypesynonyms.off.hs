-- LiberalTypeSynonyms off: a synonym is applied to all its parameters
-- (4.2.2) before any expansion, so `Apply Id Int` is refused, with D11's
-- hint. GHC 9.4.7 refuses it too.
module Main (main) where

type Id a = a
type Apply f a = f a

one :: Apply Id Int
one = 1

main :: IO ()
main = print one
