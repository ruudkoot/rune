{-# LANGUAGE Haskell2010, Rank2Types, PolymorphicComponents #-}
-- Rank2Types and PolymorphicComponents, GHC's other names of RankNTypes,
-- each read as it (GHC 9.4.7 warns of neither).
module Main (main) where

data Id = Id (forall a. a -> a)

both :: Id -> (Int, Bool)
both (Id f) = (f 1, f True)

main :: IO ()
main = print (both (Id id))
