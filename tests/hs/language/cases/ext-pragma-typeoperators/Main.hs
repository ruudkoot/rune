{-# LANGUAGE Haskell2010, TypeOperators #-}
-- TypeOperators on by the header of a module of Haskell 2010.
module Main (main) where

infixr 5 :+:
data a :+: b = L a | R b
  deriving Show

main :: IO ()
main = print (R (L True) :: Int :+: Bool :+: Char)
