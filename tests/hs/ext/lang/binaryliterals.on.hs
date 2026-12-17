-- BinaryLiterals on (D36's probe, X1's binlit.hs): `0b1` is one literal, the
-- binary 1, where 2.5 reads `0` applied to `b1` (binaryliterals.off).
-- GHC 9.4.7 prints the same.
module Main (main) where

instance Show (a -> b) where show _ = "<function>"
instance Eq (a -> b) where _ == _ = False
instance Num b => Num (a -> b) where
  fromInteger n = \_ -> fromInteger n
  f + g = \x -> f x + g x
  f * g = \x -> f x * g x
  negate f = negate . f
  abs f = abs . f
  signum f = signum . f

b1 :: Int
b1 = 7

x :: Int
x = 0b1

main :: IO ()
main = print x
