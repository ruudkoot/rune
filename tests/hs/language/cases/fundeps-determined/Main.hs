{-# LANGUAGE Haskell2010, FunctionalDependencies, FlexibleInstances, FlexibleContexts, UndecidableInstances #-}
-- GHC's HasKey and T3108's C1: an instance's context names a variable its
-- head has not, which the context's dependency determines from the
-- head's, for a class without dependencies (Eq, Ord, Name)
module Main (main) where

class Ord k => HasKey x k | x -> k where
  key :: x -> k

newtype Keyed x = Keyed x

instance HasKey x k => Eq (Keyed x) where
  Keyed a == Keyed b = key a == key b

instance HasKey x k => Ord (Keyed x) where
  compare (Keyed a) (Keyed b) = compare (key a) (key b)

data Person = Person String Int

instance HasKey Person Int where
  key (Person _ n) = n

class Name a where
  name :: a -> String

instance (HasKey x k, Show k) => Name (Keyed x) where
  name (Keyed a) = "key " ++ show (key a)

main :: IO ()
main = do
  let p = Keyed (Person "a" 2)
      q = Keyed (Person "b" 1)
  print (p == q, compare p q, maximum [name p, name q])
