-- LiberalTypeSynonyms: a synonym still given fewer arguments than its
-- parameters after the synonyms are expanded is refused, here `Id` as the
-- argument of a data type, whose kind it has. GHC 9.4.7 refuses it too.
module Main (main) where

type Id a = a
data Box f = Box (f Int)

boxed :: Box Id
boxed = undefined

main :: IO ()
main = return ()
