{-# LANGUAGE KindSignatures, StandaloneKindSignatures #-}
-- Data.Kind's `Type`, the kind of types, in a binder's kind and a type's
-- kind signature, in 2010's library (the haskell2010 roadmap's M19).
module Main (main) where

import Data.Kind (Type)

newtype Wrap (f :: Type -> Type) a = Wrap (f a)

type Phantom :: (Type -> Type) -> Type
data Phantom f = Phantom

phantom :: Phantom Maybe
phantom = Phantom

main :: IO ()
main = case (Wrap (Just 'k'), phantom) of (Wrap m, Phantom) -> print m
