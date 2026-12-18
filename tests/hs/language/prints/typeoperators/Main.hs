{-# LANGUAGE Haskell2010, TypeOperators, StandaloneKindSignatures, KindSignatures #-}
{-# LANGUAGE LiberalTypeSynonyms, MultiParamTypeClasses, GADTSyntax #-}
module Main (main, (:+:)(..), (:=:)(..), Flip) where

infixr 5 :+:
type (:+:) :: * -> * -> *
data a :+: b = L a | R b
  deriving Show

infixl 6 +
data a + b = Plus a b
  deriving Show

newtype (f :.: (g :: * -> *)) a = Comp (f (g a))

data Tagged a b where
  Tag :: a :+: b -> Tagged a b

class a :=: b where
  conv :: a -> b

instance Int :=: Integer where
  conv = toInteger

instance (:=:) Bool Int where
  conv b = if b then 1 else 0

type Flip f a b = b `f` a
type Id a = a
type Apply f a = f a

three :: Int :+: Bool :+: Char
three = R (R 'c')

sums :: Int + Bool + (Char :+: ())
sums = Plus (Plus 1 True) (L 's')

twice :: a :=: b => a -> (b, b)
twice x = (conv x, conv x)

flipped :: Flip Either Int (Apply Id Bool)
flipped = Left True

main :: IO ()
main = do
  print three
  print sums
  print (twice (2 :: Int) :: (Integer, Integer))
  print (flipped, case Comp (Just [1 :: Int]) of Comp m -> m)
  print (case Tag three of Tag t -> t)
