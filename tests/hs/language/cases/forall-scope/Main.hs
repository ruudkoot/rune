{-# LANGUAGE Haskell2010, ExplicitForAll #-}
-- A signature with `forall` binds every variable it names (M24): `b` is
-- not in scope
module Main (main) where

f :: forall a. a -> b -> a
f x _ = x

main :: IO ()
main = print (f 'a' ())
