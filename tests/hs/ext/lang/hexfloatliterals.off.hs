-- HexFloatLiterals off (D36's probe, X1's hexfloat.hs): Haskell 2010's
-- float is decimal (2.5), so `0x1p4` is the hexadecimal `0x1` applied to
-- the variable `p4`, here a function by the instances below;
-- HexFloatLiterals reads it as one literal, 1 * 2^4 (hexfloatliterals.on).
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
instance Fractional b => Fractional (a -> b) where
  fromRational r = \_ -> fromRational r
  recip f = recip . f

p4 :: Double
p4 = 3

x :: Double
x = 0x1p4

main :: IO ()
main = print x
