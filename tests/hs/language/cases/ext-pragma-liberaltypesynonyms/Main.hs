{-# LANGUAGE Haskell2010, LiberalTypeSynonyms #-}
-- LiberalTypeSynonyms on by the header of a module of Haskell 2010.
module Main (main) where

type Id a = a
type Apply f a = f a

one :: Apply Id Int
one = 1

main :: IO ()
main = print one
