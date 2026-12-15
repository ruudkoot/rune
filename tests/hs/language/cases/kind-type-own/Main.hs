{-# LANGUAGE KindSignatures #-}
-- A type of the program's named `Type` is no kind: a kind that names it is
-- refused, as a type used as a kind is DataKinds'.
module Main (main) where

data Type = Type

newtype Wrap (f :: Type -> Type) a = Wrap (f a)

three :: (Int :: Type)
three = 3

main :: IO ()
main = return ()
