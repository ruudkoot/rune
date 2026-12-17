{-# LANGUAGE Haskell2010, EmptyCase, EmptyDataDecls, MultiWayIf, QualifiedDo #-}
-- M19e's forms through --print and --print-layout: a multi-way `if` nested
-- in another's guard and in a case's, whose guards the print must end
-- where the source's layout does, `M.do` and a `case` of no alternatives.
module Main (main) where

import qualified Prelude as P
import Prelude

data Void

absurd :: Void -> a
absurd v = case v of {}

pick :: Int -> String
pick x = if | x < 10 -> if | even x -> "small even"
                           | otherwise -> "small odd"
            | otherwise -> "big"

f3 :: Int -> Int
f3 x = case x of
         x' | even x' -> if | x' > 2 -> 1 | otherwise -> 2
            | otherwise -> 3

pairs :: [(Int, Char)]
pairs = P.do
  n <- [1, 2]
  let c = if | n == 1 -> 'a'
             | otherwise -> 'b'
  [(n, c)]

main :: IO ()
main = do
  print (map pick [2, 3, 20], map f3 [1, 2, 4], pairs)
  print (length [absurd undefined :: Int])
