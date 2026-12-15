-- rows: lib.r.numeric.floattodigits.shortest.h2010 lib.numeric.floattodigits.h2010 R163
-- Report 2010 38, as 98's 14.1 and 14.4: floatToDigits' first digit is not 0 at the 23 Doubles below about 1e-294
-- where 98's estimate k0 = (p - 1 + e0) * 3 `div` 10 errs high and fixup, which only raises it, keeps it: 2^-1070
-- to 2^-980 by steps of 2^10, and values just above 2^-1020 to 2^-980. rhc takes base's estimate, base 4.3's code,
-- which 38 documents (readings.md R163, the owner's word of 2026-12-15), so 2^-1070 is ([8],-322) and shows as
-- 8.0e-323, where 98's code gives ([0,8],-321) and 0.8e-322. (2 ^^ (-1070) is 0.0, the recip of 2^1070, an
-- infinity.) The expected output is GHC 9.4.7's.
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
  print (length values, all (\v -> head (fst (floatToDigits 10 v)) /= 0) values, all (\v -> read (show v) == v) values)
