-- StandaloneDeriving (the haskell2010 roadmap's M21): deriving declarations make chapter 11's instances, each with
-- the context written, for a recursive type, a record, an enumeration and a type of one constructor; GHC 9.4.7 prints
-- the same.
module Main (main) where

data List a = Nil | Cons a (List a)
data P a b = P { first :: a, second :: b }
data Colour = Red | Green | Blue
data Pair = Pair Bool Colour

deriving instance Eq a => Eq (List a)
deriving instance Ord a => Ord (List a)
deriving instance Show a => Show (List a)
deriving instance (Show a, Show b) => Show (P a b)
deriving instance (Read a, Read b) => Read (P a b)
deriving instance Eq Colour
deriving instance Ord Colour
deriving instance Show Colour
deriving instance Enum Colour
deriving instance Bounded Colour
deriving instance Eq Pair
deriving instance Ord Pair
deriving instance Show Pair
deriving instance Bounded Pair

main :: IO ()
main = do
  let xs = Cons 1 (Cons 2 Nil) :: List Int
  print xs
  print (xs == xs, compare xs (Cons 1 Nil), Nil < xs)
  print (P { first = 'x', second = [Red ..] })
  print (read "P {first = 1, second = True}" :: P Int Bool)
  print (minBound :: Pair, maxBound :: Pair)
  print (succ Red, [minBound .. maxBound :: Colour])
