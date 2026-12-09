-- BinaryLiterals off (D36's probe, X1's binlit.hs): Haskell 2010's integer
-- is decimal, octal `0o` or hexadecimal `0x` (2.5), so `0b1` is the literal
-- `0` applied to the variable `b1`, here a function by the instance below;
-- BinaryLiterals reads it as one literal, 1 (binaryliterals.on).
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
