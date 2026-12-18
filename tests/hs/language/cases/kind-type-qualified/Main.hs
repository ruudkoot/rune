{-# LANGUAGE KindSignatures #-}
-- Data.Kind's `Type` by a qualified name: the renamer knows it by the
-- entity it resolves to, not by its spelling.
module Main (main) where

import qualified Data.Kind as K

newtype Wrap (f :: K.Type -> K.Type) a = Wrap (f a)

main :: IO ()
main = case Wrap [True] of Wrap m -> print m
