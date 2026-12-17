-- rows: tr.lit.float std.float.ieee R162
-- Report 3.2 and 6.4, readings.md R162: a floating literal is fromRational of its exact value, which rhc rounds to
-- the nearest Float or Double: past the type's range an infinity (6.4's "special value"), below it zero, and a literal
-- of any number of digits the one nearest number; a literal pattern matches by that value. rhc stopped on the first
-- (Mid's reader refused Core to Mid's `inf`), and the VMs refused the long ones (a real's text past 64 characters).
-- GHC 9.4.7 prints the same under -XHaskell98 and -XHaskell2010.
module Main (main) where

main :: IO ()
main = do
  print (1e50 :: Float, 1e-50 :: Float, negate 1e50 :: Float)
  print (3.4028235e38 :: Float, 3.4028236e38 :: Float, 1.0e-45 :: Float)
  print (1e400 :: Double, 1e-400 :: Double)
  print (0.1234567890123456789012345678901234567890123456789012345678901234567890 :: Double)
  print (1234567890123456789012345678901234567890123456789012345678901234567890.0 :: Double)
  print (0.1234567890123456789012345678901234567890123456789012345678901234567890 :: Float)
  print (isInfinite (1e50 :: Float), isInfinite (1e400 :: Double), map (* 2) [1e39, 1e-46 :: Float])
  print (case (1e50 :: Float) of { 1e60 -> "an infinity"; _ -> "finite" })
  print (case (0.1 :: Double) of
           { 0.1000000000000000000000000000000000000000000000000000000000000000001 -> "the same"; _ -> "another" })
