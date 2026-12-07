-- a module of Haskell 98: its values' variables are numbered by no order
-- a type argument names
module Old (twice) where

twice :: (a -> a) -> a -> a
twice f = f . f
