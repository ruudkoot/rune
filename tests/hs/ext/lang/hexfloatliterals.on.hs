-- HexFloatLiterals on (D36's probe, X1's hexfloat.hs): `0x1p4` is one
-- literal, 1 * 2^4, where 2.5 reads `0x1` applied to `p4`
-- (hexfloatliterals.off).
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
