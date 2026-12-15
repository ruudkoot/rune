-- HexFloatLiterals and NegativeLiterals past a type's range (readings.md R162): a hexadecimal literal is the type's
-- nearest value, past Float's or Double's bound an infinity and below it zero, and a negative literal the same with
-- its sign, as a decimal literal is (lang/tr.lit.float.range). rhc stopped on the Floats' infinities.
-- GHC 9.4.7 prints the same.
module Main (main) where

main :: IO ()
main = do
  print (0x1p200 :: Float, -0x1p200 :: Float, -1e50 :: Float, -0x1p-200 :: Float)
  print (0x1p2000 :: Double, -1e400 :: Double, -0x1.8p1 :: Float)
