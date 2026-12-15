{-# LANGUAGE Haskell2010, BinaryLiterals, HexFloatLiterals, NumericUnderscores, NegativeLiterals #-}
{-# LANGUAGE LexicalNegation, MultilineStrings, UnicodeSyntax, NumDecimals, NondecreasingIndentation #-}
module Main (main) where

twice ∷ Int → Int
twice n = n * 2

s :: String
s = """
    one\t"quoted"
      two \
    \three
    """

main :: IO ()
main = case () of
  () -> do
  let x = 4 :: Int
  print (0b1_01 :: Int, 0x1.8p1 :: Double, 1_000e-3 :: Int, -0.0 :: Double)
  print (abs -3 :: Int, twice 1e3, map (- 2) [10, 20 :: Int], negate -x, abs -x `div` 2)
  putStrLn s
