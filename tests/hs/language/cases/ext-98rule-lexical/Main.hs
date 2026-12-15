{-# LANGUAGE BinaryLiterals, HexFloatLiterals, NumericUnderscores, NegativeLiterals #-}
{-# LANGUAGE LexicalNegation, MultilineStrings, UnicodeSyntax, NumDecimals #-}
{-# LANGUAGE NondecreasingIndentation #-}
-- A module of Haskell 98 reads no name of its header but an edition's (D6):
-- none of M19's lexical names is on, and each literal, `-` and `→` is read
-- as Haskell 98 reads it. The instance makes a function of a literal
-- applied to a variable.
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
