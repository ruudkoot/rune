{-# LANGUAGE Haskell2010, NoDatatypeContexts #-}
module Main (main) where

data Eq a => Set a = Set [a]

main :: IO ()
main = case Set "ab" of Set xs -> print xs
