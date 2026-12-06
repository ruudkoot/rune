-- rows: std.arith.quotrem.law
-- Report 6.4, with chapter 18 of the 2010 Report: Int's arithmetic is modulo 2^n, 2^63 here (the haskell2010 roadmap's
-- D21, in both modes), so that its bounds are passed by wrapping; minBound `quot` (-1) and `div` (-1) are minBound and
-- their remainders 0, the law of quot and rem holding there too; succ maxBound stays an error.
module Main (main) where

main :: IO ()
main = do
  let lo = minBound :: Int
      hi = maxBound :: Int
  print (hi + 1 == lo, lo - 1 == hi, negate lo == lo, abs lo == lo)
  print (hi * 2, lo * (-1) == lo, hi * hi)
  print (lo `quot` (-1) == lo, lo `rem` (-1), lo `div` (-1) == lo, lo `mod` (-1))
  print (lo `quotRem` (-1) == (lo, 0), lo `divMod` (-1) == (lo, 0))
  print ((lo `quot` (-1)) * (-1) + lo `rem` (-1) == lo)
  print (fromInteger (toInteger hi + 1) == lo, fromInteger (2 ^ 70 + 5) :: Int, fromIntegral (2 ^ 64 - 1 :: Integer) :: Int)
  print (sum (replicate 4 hi))
  print (succ hi)
