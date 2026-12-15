-- NumericUnderscores off (D36's probe, X1's numund.hs): a numeric literal
-- has no underscore (2.5), so `1_000` is the literal `1` applied to the
-- variable `_000`, here a function by the instance below;
-- NumericUnderscores reads it as one literal, 1000 (numericunderscores.on).
-- GHC 9.4.7 refuses it, "Illegal underscores in integer literals", in
-- every mode: the expected answer is the Report's (the roadmap's D39).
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
