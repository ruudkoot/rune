-- NoDatatypeContexts: a context on `data` refused, which both editions
-- allow (4.2.1); GHC 9.4.7 refuses it so too.
module Main (main) where

data Eq a => Set a = Set [a]

main :: IO ()
main = case Set "ab" of Set xs -> print xs
