-- NumericUnderscores on (D36's probe, X1's numund.hs): `1_000` is one
-- literal, 1000, where 2.5 reads `1` applied to `_000`
-- (numericunderscores.off).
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

_000 :: Int
_000 = 7

x :: Int
x = 1_000

main :: IO ()
main = print x
