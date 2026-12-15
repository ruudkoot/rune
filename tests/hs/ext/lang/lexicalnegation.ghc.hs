-- LexicalNegation: GHC's testsuite, parser/should_run/LexNegLit: a negative
-- literal is `fromInteger (-123)` and `fromRational ((-3) % 2)`, not a
-- `negate`; `-x` a negation; `5-1` a subtraction, not `5 (-1)`; `-0` and
-- `-0.0` negations of 0 (GHC's Note [Negative zero]); octal and
-- hexadecimal negative literals. Methods not given are bottom, unused; Eq
-- derived too, a superclass of the Report's Num (6.4), not of GHC's.
-- GHC 9.4.7 prints the same, with its warnings of the methods.
module Main (main) where

data FreeNum
  = FromInteger Integer
  | FromRational Rational
  | Negate FreeNum
  | FreeNum `Subtract` FreeNum
  deriving (Eq, Show)

instance Num FreeNum where
  fromInteger = FromInteger
  negate = Negate
  (-) = Subtract

instance Fractional FreeNum where
  fromRational = FromRational

main = do
  print (-123 :: FreeNum)
  print (-1.5 :: FreeNum)
  print (let x = 5 in -x :: FreeNum)
  print (5-1 :: FreeNum)  -- unlike NegativeLiterals, we parse it as (5 - 1), not (5 (-1))
  print (-0 :: FreeNum)
  print (-0.0 :: FreeNum)
  print (-0o10 :: FreeNum)
  print (-0x10 :: FreeNum)
