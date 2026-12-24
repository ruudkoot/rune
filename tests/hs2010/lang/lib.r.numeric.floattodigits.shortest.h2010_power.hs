-- rows: lib.numeric.floattodigits.h2010 R165
-- Report 2010 38.1: at a mantissa that is a power of the radix, with e >= 0, rhc takes base's low margin b^e
-- (GHC.Float, base 4.3.1.0), where 98's code, which 98 mode keeps, gives b (readings.md R165, the owner's word of
-- 2026-12-23), so the digits of 2^70 are the shortest that read back; and show, by showFloat, prints them. The
-- expected output is GHC 9.4.7's.
module Main (main) where

import Numeric

main :: IO ()
main = do
  print (floatToDigits 10 (2 ^ 70 :: Double), floatToDigits 10 (2 ^ 70 :: Float))
  putStrLn (showFloat (2 ^ 70 :: Double) "" ++ " " ++ showFloat (2 ^ 70 :: Float) "")
  print (floatToDigits 10 (2 ^ 60 :: Double), floatToDigits 10 (2 ^ 100 :: Float), floatToDigits 2 (2 ^ 70 :: Double))
  print (read (showFloat (2 ^ 70 :: Double) "") == (2 ^ 70 :: Double), read (showFloat (2 ^ 70 :: Float) "") == (2 ^ 70 :: Float))
  print (2 ^ 70 :: Double, 2 ^ 70 :: Float)
