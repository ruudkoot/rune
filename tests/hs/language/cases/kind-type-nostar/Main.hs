{-# LANGUAGE KindSignatures, NoStarIsType #-}
-- NoStarIsType: `*` is no kind, and Data.Kind's `Type` names the kind of
-- types.
module Main (main) where

import Data.Kind (Type)

newtype Wrap (f :: Type -> Type) a = Wrap (f a)

main :: IO ()
main = case Wrap (Just 'n') of Wrap m -> print m
