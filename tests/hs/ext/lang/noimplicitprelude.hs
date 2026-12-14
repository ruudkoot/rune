-- NoImplicitPrelude: the Prelude's implicit import (5.6.1) left out, so a
-- module that does not import the Prelude names only what it declares and
-- what it imports. Its own `map`, `Maybe`, `show` and `(+)` clash with
-- nothing here, which they would with the Prelude's (noimplicitprelude.off
-- in tests/hs/ext/errors). What the Report defines by the Prelude's
-- classes and functions is still the Prelude's, which no name in scope
-- gives: a literal and a literal's pattern, a negative literal, an
-- arithmetic sequence, a comprehension's guard, `do`, and the default type
-- of an ambiguous one. GHC 9.4.7 prints the same of the program with
-- Haskell 2010's modules, System.IO, Data.Char and Data.List.
module Main (main) where

import IO (IO, putStrLn, print)
import Char (Char, toUpper, isAlpha)
import List (sort)

data Maybe a = Nothing | Just a

map :: (a -> b) -> [a] -> [b]
map _ [] = []
map f (x : xs) = f x : map f xs

(+) :: [a] -> [a] -> [a]
[] + ys = ys
(x : xs) + ys = x : (xs + ys)

show :: Maybe [Char] -> [Char]
show Nothing = "nothing"
show (Just s) = map toUpper s

digit :: Char -> [Char]
digit c = case c of { '0' -> "zero"; _ -> [c] }

main :: IO ()
main = do
  putStrLn (show (Just "just") + ", " + show Nothing)
  print (sort [3, -1, 2])
  print [1 .. 4]
  print [toUpper c | c <- "a-b", isAlpha c]
  putStrLn (digit '0' + digit '7')
