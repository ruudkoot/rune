{-# LANGUAGE Haskell2010, ExistentialQuantification #-}
-- M25: existential constructors in one module, taken apart and built in
-- another through the store: their hidden types, their contexts'
-- dictionaries and a parameter shadowed
module Shapes (Shape (..), Tagged (..), area, describe) where

class HasArea a where
  areaOf :: a -> Double

data Square = Square Double
data Circle = Circle Double

instance HasArea Square where
  areaOf (Square s) = s * s

instance HasArea Circle where
  areaOf (Circle r) = 3 * r * r

data Shape = forall a. HasArea a => Shape String a | forall a. (Show a, HasArea a) => Named a

instance Show Square where
  show (Square s) = "Square " ++ show s

area :: Shape -> Double
area (Shape _ a) = areaOf a
area (Named a) = areaOf a

data Tagged t = forall t. Show t => Tagged t

describe :: [Shape]
describe = [Shape "square" (Square 2), Shape "circle" (Circle 1), Named (Square 3)]
