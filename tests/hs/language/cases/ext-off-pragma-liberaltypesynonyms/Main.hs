{-# LANGUAGE Haskell2010, NoLiberalTypeSynonyms #-}
-- LiberalTypeSynonyms on by -X, off by the header, the last step.
module Main (main) where

type Id a = a
type Apply f a = f a

one :: Apply Id Int
one = 1

main :: IO ()
main = print one
