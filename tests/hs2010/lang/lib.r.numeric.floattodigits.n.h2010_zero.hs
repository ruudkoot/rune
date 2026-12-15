-- rows: lib.numeric.floattodigits.h2010 lib.r.numeric.floattodigits.value.h2010 lib.r.numeric.floattodigits.range.h2010 R163
-- Report 2010 38.1: floatToDigits of 0, and of -0, has n >= 1, x = 0.d1...dn * base^e and 0 <= di <= base-1, as of
-- every x >= 0: ([0],0) in each base, at Double and Float. rhc's Numeric of 2010 takes base 4.3's equation of 0,
-- whose documentation 38 is (provenance.tsv, readings.md R163, the owner's word of 2026-12-15), where 98's printed code,
-- which 98 mode keeps, gives ([],0), n = 0. How 0 shows is lib.r.numeric.signed.float.h2010_zero's. The expected
-- output is GHC 9.4.7's over its base (under the 2010 shim, whose Numeric is 98's code, GHC gives ([],0)).
-- Written from lib.r.numeric.floattodigits.zero.h2010_exact, whose row, 98's code's ([],0), is no clause of 2010.
module Main (main) where

import Numeric (floatToDigits)

main :: IO ()
main = do
  print ([floatToDigits b (0 :: Double) | b <- bases], [floatToDigits b (-0.0 :: Double) | b <- bases])
  print ([floatToDigits b (0 :: Float) | b <- bases], [floatToDigits b (-0.0 :: Float) | b <- bases])
  print ([holds b x | b <- bases, x <- [0, -0.0 :: Double]], [holds b x | b <- bases, x <- [0, -0.0 :: Float]])
  where bases = [2, 10, 16]
        holds :: (RealFloat a) => Integer -> a -> (Bool, Bool, Bool)
        holds b x = let (ds, e) = floatToDigits b x
                    in (length ds >= 1,
                        foldr (\d acc -> (fromIntegral d + acc) / fromInteger b) 0 ds * fromInteger b ^^ e == toRational x,
                        all (\d -> d >= 0 && toInteger d <= b - 1) ds)
