{-# LANGUAGE Haskell2010, TypeOperators, StandaloneKindSignatures, KindSignatures #-}
-- The tree of type operators, before fixity, and a type's kind signature.
module Main (main) where

infixr 5 :+:
type (:+:) :: * -> * -> *
data a :+: b = L a | R b

type T :: (* -> *) -> *
data T f = T (f Int)

x :: Int :+: Bool `Either` Char -> (:+:) () ()
x = undefined

main :: IO ()
main = return ()
