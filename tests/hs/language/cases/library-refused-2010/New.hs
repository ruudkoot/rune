{-# LANGUAGE Haskell2010 #-}
-- a module of Haskell 2010 in a program of 98, whose library has no `Data.List`
module New (sorted) where
import Data.List (sort)

sorted :: Ord a => [a] -> [a]
sorted = sort
