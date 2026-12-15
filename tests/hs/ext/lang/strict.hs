-- Strict (GHC's strict.rst): each match's outermost pattern a bang, a
-- function's arguments, a lambda's, a case's alternatives and a
-- statement's, and each binding of `let` and `where` strict; `~p` is lazy
-- again, a nested pattern is untouched, the top level's bindings are lazy,
-- and Strict brings StrictData. The last line passes a bottom to a
-- function that never uses it. GHC 9.4.7 prints the same and ends the same.
module Main (main) where

data T = T Int Int
data L = L ~Int Int

-- `~` undoes the bang
lazyArg :: Int -> Int
lazyArg ~_ = 1

-- the field under Just is not made strict
nested :: Maybe Int -> Int
nested (Just _) = 2
nested Nothing = 0

-- a binding of the top level stays lazy
unused :: Int
unused = undefined

-- a binding of `where` used by neither branch, evaluated all the same
withWhere :: Bool -> Int
withWhere b = if b then 3 else 4
  where m = length [1 .. 10 :: Int]

ignore :: Int -> Int
ignore _ = 9

main :: IO ()
main = do
  print (lazyArg undefined)
  print (nested (Just undefined))
  print (case L undefined 5 of L _ y -> y)
  print ((\x -> x + 1) (5 :: Int))
  print (withWhere True)
  let p = T 6 7
  print (case p of T a b -> a + b)
  x <- return (8 :: Int)
  print x
  print [y | y <- [1, 2, 3 :: Int]]
  print (ignore undefined)
