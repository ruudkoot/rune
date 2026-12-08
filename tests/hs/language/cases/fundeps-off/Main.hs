{-# LANGUAGE Haskell2010, MultiParamTypeClasses #-}
-- a class's functional dependency, refused without FunctionalDependencies
module Main (main) where

class C a b | a -> b where
  op :: a -> b

main :: IO ()
main = return ()
