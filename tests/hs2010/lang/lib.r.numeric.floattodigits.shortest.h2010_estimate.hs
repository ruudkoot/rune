-- rows: lib.numeric.floattodigits.h2010 lib.r.numeric.floattodigits.n.h2010 R163
-- Report 2010 38.1: floatToDigits' digits at the 23 Doubles below about 1e-294 where 98's estimate
-- k0 = (p - 1 + e0) * 3 `div` 10 errs high and fixup, which only raises it, keeps a leading zero: 2^-1070 to 2^-980
-- by steps of 2^10, and values just above 2^-1020 to 2^-980. rhc's Numeric takes base's estimate, base 4.3's code,
-- whose documentation 38 is (readings.md R163, the owner's word of 2026-12-15), so 2^-1070 is ([8],-322) and shows
-- as 8.0e-323, as in 98 mode, where 98's printed code gives ([0,8],-321) and 0.8e-322; and each has n >= 1 (38.1).
-- (2 ^^ (-1070) is 0.0, the recip of 2^1070, an infinity.) The expected output is GHC 9.4.7's.
-- Written by hand from 98's lib.r.numeric.floattodigits.d1_estimate: 2010's chapter 38 gives prose where 98's 14 gave the code that rhc's Numeric is.
module Main (main) where

import Numeric (floatToDigits)

values :: [Double]
values =
  [encodeFloat 1 k | k <- [-1070, -1060 .. -980]]
  ++ [encodeFloat (2 ^ 52 + i) (lx - 52) | (lx, is) <- above, i <- is]
  where
    above = [(-1020, [1, 2 ^ 40, 2 ^ 48]), (-1010, [1, 2 ^ 40, 2 ^ 48]), (-1000, [1, 2 ^ 40, 2 ^ 48]),
             (-990, [1, 2 ^ 40]), (-980, [1, 2 ^ 40])]

main :: IO ()
main = do
  let x = encodeFloat 1 (-1070) :: Double
  print (floatToDigits 10 x, show x, 0.5 ^ 1070 == x)
  print (show x == "8.0e-323", floatToDigits 10 x == ([8], -322))
  mapM_ (\v -> putStrLn (show (floatToDigits 10 v) ++ " " ++ show v)) values
  print (length values, all (\v -> length (fst (floatToDigits 10 v)) >= 1) values,
         all (\v -> head (fst (floatToDigits 10 v)) /= 0) values, all (\v -> read (show v) == v) values)
