{-# LANGUAGE KindSignatures #-}
-- Data.Kind's `Type` through a re-export: it is the same entity, so the
-- kind of types.
module Main (main) where

import qualified Kinds as Q

newtype Wrap (f :: Q.Type -> Q.Type) a = Wrap (f a)

main :: IO ()
main = case Wrap (Right 'r' :: Either () Char) of Wrap m -> print m
