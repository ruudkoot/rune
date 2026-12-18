-- NegativeLiterals: `-` and a digit after no closing token is one literal,
-- `fromInteger (-1)` (GHC 9.0's rule, its proposal 229): an argument
-- (`f -1`, `abs -3`), a pattern, a list's element and an enumeration's
-- bounds, `-2 ^ 2` the literal squared; after a closing token (`x-1`) and
-- with a space (`x - 1`, `- x`, `(- 2)`) the `-` is 3.4's, and `-x` too, as
-- no digit follows. `-0` and `-0.0` are negative zero at Double. `Lit`
-- shows a literal as `fromInteger` and `negate` make it.
-- GHC 9.4.7 prints the same.
module Main (main) where

data Lit = FromInteger Integer | Negate Lit deriving (Eq, Show)

instance Num Lit where
  fromInteger = FromInteger
  negate = Negate
  _ + _ = error "Lit"
  _ * _ = error "Lit"
  abs _ = error "Lit"
  signum _ = error "Lit"

f :: Int -> Int
f -1 = 10
f n = n

main :: IO ()
main = do
  print (f -1, f 5, abs -3, [1,-2], (-4), -0.0 :: Double, -0 :: Double)
  let x = 3 :: Int
  print (x-1, x - 1, negate -2 :: Int, (- 2) :: Int, - x, -x, (-x))
  print (-1 :: Lit, - 1 :: Lit, -2 ^ 2 :: Int, - 2 ^ 2 :: Int)
  print (case -1 :: Int of { -1 -> "minus one"; _ -> "other" }, [-3 .. -1 :: Int])
