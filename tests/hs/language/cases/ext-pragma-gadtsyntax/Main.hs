{-# LANGUAGE Haskell2010, GADTSyntax #-}
-- GADTSyntax on by the header of a module of Haskell 2010.
module Main (main) where

data T a where
  C, D :: a -> T a
  deriving Show

main :: IO ()
main = print [C (), D ()]
