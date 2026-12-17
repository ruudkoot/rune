module Ops ((:+:)(..), (:*:)(P), (:=:)(..), Two) where

infixr 5 :+:
data a :+: b = L a | R b
  deriving Show

infixl 7 :*:
data a :*: b = P a b
  deriving Show

class a :=: b where
  conv :: a -> b

instance Int :=: Integer where
  conv = toInteger

instance (a :=: b) => [a] :=: [b] where
  conv = map conv

type Two a = a :*: a
