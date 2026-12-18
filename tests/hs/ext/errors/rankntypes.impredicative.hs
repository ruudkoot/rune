-- RankNTypes gives a polytype to a function's argument or result and to a
-- constructor's field, never to a type constructor's argument: a list of
-- polymorphic functions is an impredicative type (ImpredicativeTypes),
-- which rhc does not support (GHC's tcfail197). GHC 9.4.7 refuses it too.
module Main (main) where

ids :: [forall a. a -> a]
ids = []

main :: IO ()
main = print (length ids)
