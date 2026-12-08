-- Report 4.3.4 (E8's probe p01, as written): a 2010 program whose ambiguous types default by default (Integer, Double),
-- at the Prelude's classes and at those of the library's modules: genericLength, showHex and showFFloat, Ratio,
-- Complex, a Bits context, a pattern guard, read, rounding and the enumerations.
module Main where
import Data.List (genericLength)
import Numeric (showHex, showFFloat)
import Data.Ratio
import Data.Complex
import Data.Bits
x = 5
avg :: [Double] -> Double
avg xs = sum xs / genericLength xs
isZero :: Num a => a -> Bool
isZero x = x == 0
f (-1) = "minus one"
f 0 = "zero"
f _ = "other"
g :: Bits a => a -> a
g y = y + 1
h :: Int -> String
h n | Just m <- lookup n [(1,2)], m > 1 = "pg " ++ show m
    | otherwise = "none"
main = do
  print (2 + 3)
  print (2.5 * 2)
  print (2 ^ 10)
  print x
  print (avg [1,2,3,4])
  print (isZero 0, isZero 3.5)
  mapM_ print [1, 2, 3]
  print (length [1..10])
  putStrLn (showHex 255 "" ++ " " ++ showFFloat (Just 2) 3.14159 "")
  print (3 % 4 + 1 % 4 :: Rational)
  print ((1 :+ 2) * (3 :+ 4) :: Complex Double)
  print (g (5 :: Int), (6 :: Int) .&. 3, shiftL 1 10 :: Integer)
  print (if x > 3 then "big" else "small")
  putStrLn (f (-1) ++ " " ++ f 0 ++ " " ++ f 7)
  print (read "5" + 1)
  putStrLn (h 1 ++ " " ++ h 2)
  print (fromIntegral (3 :: Int) / 2)
  print (round 2.5, round 3.5, truncate (-2.7), ceiling 2.1, floor (-2.1))
  print (toRational (0.75 :: Double))
  print [1.0, 1.5 .. 3.0]
  print (gcd 12 18, lcm 4 6, 7 `divMod` (-2), 7 `quotRem` (-2))
