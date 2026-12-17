{-# LANGUAGE Haskell2010, MultiParamTypeClasses, FlexibleInstances #-}
-- a method whose type does not mention one of its class's parameters:
-- no use of it could say which instance it means
module Main (main) where

class Container f a where
  empty :: f
  insert :: a -> f -> f

instance Container [Int] Int where
  empty = []
  insert = (:)

main :: IO ()
main = print (insert (1 :: Int) [2 :: Int])
