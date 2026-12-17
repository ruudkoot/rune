{-# LANGUAGE Haskell2010, FunctionalDependencies, FlexibleInstances #-}
-- an overlapping instance of a class with functional dependencies, which
-- Sulzmann et al. 2007's conditions exclude (Def. 5 and 11): refused, not
-- supported by rhc (D35)
module Main (main) where

class C a b | a -> b where
  op :: a -> b

instance {-# OVERLAPPABLE #-} C a Bool where
  op _ = True

instance C Int Bool where
  op _ = False

main :: IO ()
main = print (op 'x')
