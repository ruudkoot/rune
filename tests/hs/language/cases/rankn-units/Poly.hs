{-# LANGUAGE Haskell2010, RankNTypes #-}
-- M26: rank-N values, a polymorphic field and a synonym of a polytype,
-- used from another module through the store
module Poly (both, Nat (..), two, toInt, Shower, showAll, konst, Twice, twice) where

both :: (forall a. a -> a) -> (Int, Bool)
both f = (f 1, f True)

newtype Nat = Nat (forall r. (r -> r) -> r -> r)

two :: Nat
two = Nat (\s z -> s (s z))

toInt :: Nat -> Int
toInt (Nat n) = n (+ 1) 0

type Shower = forall a. Show a => a -> String

showAll :: Shower -> Int -> Bool -> String
showAll sh n b = sh n ++ sh b

konst :: Int -> forall a. a -> a
konst _ = id

type Twice = forall a. (a -> a) -> a -> a

twice :: Twice
twice f = f . f
