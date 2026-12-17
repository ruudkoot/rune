-- HexFloatLiterals: GHC's testsuite, parser/should_run/HexFloatLiterals,
-- less its lines of showHFloat, which neither library's Numeric has: a
-- hexadecimal significand with a point, an exponent of 2 or both; then a
-- Float, a value of Ratio, a Double rounded once, one past Double's
-- precision, the least subnormal Double, and a negation (3.4).
-- GHC 9.4.7 prints the same, importing Data.Ratio for 98's Ratio.
module Main (main) where

import Ratio

main :: IO ()
main = do
  print [ 0xF.0
        , 0xF.1, 0xF.01
        , 0xF1p-4, 0xF01p-8
        , 0x0.F1p4, 0x0.00F01p12
        ]
  print (0x1.8p1 :: Float, 0xA.8 :: Rational, 0x1.FFFFFFFFFFFFFp1023 :: Double)
  print (0x1.00000000000008p0 == (1 :: Double), 0x1p-1074 :: Double, - 0X1P+2 :: Double)
