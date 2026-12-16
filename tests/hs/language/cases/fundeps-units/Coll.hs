{-# LANGUAGE Haskell2010, FunctionalDependencies, FlexibleInstances #-}
-- a class with a functional dependency, its instances, and a binding
-- whose inferred type has the determined variable in its context alone,
-- each read by Main from the interface, a unit at a time
module Coll (Collection (..), Stack (..), pair, sizes) where

class Collection c e | c -> e where
  empty :: c
  insert :: e -> c -> c
  toL :: c -> [e]

instance Collection [a] a where
  empty = []
  insert = (:)
  toL = id

newtype Stack = Stack [Int]

instance Collection Stack Int where
  empty = Stack []
  insert x (Stack xs) = Stack (x : xs)
  toL (Stack xs) = xs

pair x y = insert x (insert y empty)

sizes c = (length (toL c), toL c)
