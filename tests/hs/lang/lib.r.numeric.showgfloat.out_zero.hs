-- rows: R164
-- Report 14.1 and 14.4: 0 lies outside 0.1 to 9,999,999, for which 14.1 gives scientific notation, but 14.4's code
-- chooses the form by floatToDigits' exponent, 0 at 0, and prints it in fixed form. rhc follows the code
-- (readings.md R164, the owner's word of 2026-12-23). The expected output is GHC 9.4.7's.
module Main (main) where

import Numeric (showGFloat, showFloat)

main :: IO ()
main = do
  print (showGFloat Nothing (0 :: Double) "", showGFloat (Just 2) (0 :: Double) "", showGFloat (Just 0) (0 :: Double) "")
  print (showGFloat Nothing (0 :: Float) "", showFloat (0 :: Double) "", showFloat (0 :: Float) "")
  print (0 :: Double, 0 :: Float)
