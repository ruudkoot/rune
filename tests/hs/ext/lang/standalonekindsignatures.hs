-- StandaloneKindSignatures: a type's kind declared apart from it, `type T
-- :: k`, an operator's in parentheses. The kind
-- gives each parameter its kind before inference, so one that nothing uses
-- has the kind declared, not `*`: `Phantom Maybe` is a type only by its
-- signature. A synonym's right-hand side has the kind left after its
-- parameters. GHC 9.4.7 prints the same.
module Main (main) where

type Phantom :: (* -> *) -> *
data Phantom f = Phantom

type Pair :: * -> * -> *
data Pair a b = Pair a b
  deriving Show

type Both :: * -> * -> *
newtype Both a b = Both (a, b)
  deriving Show

type Apply :: (* -> *) -> * -> *
type Apply f a = f a

type Partial :: * -> * -> *
type Partial = Either

type (:+:) :: * -> * -> *
data a :+: b = L a | R b
  deriving Show

phantom :: Phantom Maybe
phantom = Phantom

describe :: Phantom f -> String
describe Phantom = "phantom"

applied :: Apply Maybe Int
applied = Just 7

partial :: Partial Int Bool
partial = Right True

main :: IO ()
main = do
  putStrLn (describe phantom)
  print (Pair 'p' True, Both (1 :: Int, "b"))
  print (applied, partial)
  print (L 'l' :: Char :+: Int)
