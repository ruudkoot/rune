{-# LANGUAGE Haskell2010 #-}
-- Eight of M19's lexical names on, then off, by -X, in a module of Haskell
-- 2010: the last step wins, and each literal, `-` and `→` is read as
-- Haskell 2010 reads it: `0b1`, `0x1p4` and `1_000` a literal applied to a
-- variable (2.5), here a function by the instance; `n -1` a subtraction
-- (3.4) and `(- 2)` a negation (3.5); `→` an operator (2.2); `1e3` a
-- Double (2.5, 4.3.4); `""""""` three strings (2.6).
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

b1, p4, _000, n :: Int
b1 = 7
p4 = 8
_000 = 9
n = 5

(→) :: Int -> Int -> Int
a → b = a + b

g :: String -> String -> String -> Int
g """""" = 3

main :: IO ()
main = do
  print (0b1 :: Int, 0x1p4 :: Int, 1_000 :: Int)
  print (n -1, (- 2) :: Int, 1 → 2)
  print (1e3, g "" "" "")
