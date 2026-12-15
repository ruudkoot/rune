{-# LANGUAGE KindSignatures, StandaloneKindSignatures #-}
-- Data.Kind's `Type`, the kind of types, in a binder's kind, a type's
-- kind signature and a type given its kind, `(t :: k)`, in 2010's library
-- (the haskell2010 roadmap's M19).
module Main (main) where

import Data.Kind (Type)

newtype Wrap (f :: Type -> Type) a = Wrap (f a)

type Phantom :: (Type -> Type) -> Type
data Phantom f = Phantom

phantom :: (Phantom :: (Type -> Type) -> Type) Maybe
phantom = Phantom

main :: IO ()
main = case (Wrap (Just 'k'), phantom) of (Wrap m, Phantom) -> print m
