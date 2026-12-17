{-# LANGUAGE Haskell2010, BinaryLiterals, HexFloatLiterals, NumericUnderscores, NegativeLiterals #-}
{-# LANGUAGE MultilineStrings, UnicodeSyntax, NumDecimals, NondecreasingIndentation #-}
-- Eight of M19's lexical names on by the header of a module of Haskell 2010.
module Main (main) where

twice ∷ Int → Int
twice n = n * 2

s :: String
s = """
    one
      two
    """

main :: IO ()
main = case () of
  () -> do
  print (0b101 :: Int, 0x1.8p1 :: Double, 1_000_000 :: Int)
  print (abs -3 :: Int, twice 1e3)
  putStrLn s
