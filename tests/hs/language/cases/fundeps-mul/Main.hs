{-# LANGUAGE Haskell2010, FunctionalDependencies, FlexibleInstances, UndecidableInstances #-}
-- GHC's `Mul` (users guide, "Instance termination rules"): its second
-- instance breaks coverage and determines a type that is not a variable,
-- which under GHC's liberal coverage makes `f` loop; refused by the
-- Terminating Weak Coverage Condition (Sulzmann et al. 2007, Def. 14; D35)
module Main (main) where

class Mul a b c | a b -> c where
  (.*.) :: a -> b -> c

instance Mul Int Int Int where
  (.*.) = (*)

instance Mul a b c => Mul a [b] [c] where
  x .*. v = map (x .*.) v

main :: IO ()
main = print ((2 :: Int) .*. [3 :: Int])
