{-# LANGUAGE Haskell2010, NoImplicitPrelude #-}
-- NoImplicitPrelude by the header, in a module of Haskell 2010: no import
-- of the Prelude, so the module's own `map` and `Maybe` clash with nothing,
-- and a literal, a negative literal and an arithmetic sequence are still
-- the Prelude's. GHC 9.4.7 prints the same.
module Main (main) where

import System.IO (IO, putStrLn, print)
import Data.Char (Char, toUpper)
import Data.List (sort)

data Maybe a = Nothing | Just a

map :: (a -> b) -> [a] -> [b]
map _ [] = []
map f (x : xs) = f x : map f xs

shown :: Maybe [Char] -> [Char]
shown Nothing = "nothing"
shown (Just s) = map toUpper s

main :: IO ()
main = do
  putStrLn (shown (Just "just"))
  print (sort [3, -1, 2])
  print [1 .. 4]
