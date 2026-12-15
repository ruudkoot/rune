-- NegativeLiterals: GHC's testsuite, parser/should_run/NegativeZero (GHC's
-- #13211): `-0` and `-0.0` are negations of a literal 0, so that each is a
-- negative zero at Float and Double, where `fromInteger 0` and
-- `fromRational 0` are not (GHC's Note [Negative zero]).
-- GHC 9.4.7 prints the same.
module Main (main) where

floatZero0 = 0 :: Float
floatZero1 = 0.0 :: Float

floatNegZero0 = -0 :: Float
floatNegZero1 = -0.0 :: Float

doubleZero0 = 0 :: Double
doubleZero1 = 0.0 :: Double

doubleNegZero0 = -0 :: Double
doubleNegZero1 = -0.0 :: Double

main = do
    print (isNegativeZero floatZero0)
    print (isNegativeZero floatZero1)
    print (isNegativeZero floatNegZero0)
    print (isNegativeZero floatNegZero1)
    print (isNegativeZero doubleZero0)
    print (isNegativeZero doubleZero1)
    print (isNegativeZero doubleNegZero0)
    print (isNegativeZero doubleNegZero1)
