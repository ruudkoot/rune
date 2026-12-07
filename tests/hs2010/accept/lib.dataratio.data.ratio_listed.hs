-- Report 2010 22: data (Integral a) => Ratio a, and type Rational = Ratio Integer: an import of Data.Ratio that lists
-- Ratio, Rational, (%), numerator, denominator and approxRational compiles, Ratio at Int and at Integer.
module Main (main) where

import Data.Ratio (Ratio, Rational, (%), numerator, denominator, approxRational)

half :: Ratio Int
half = 1 % 2

third :: Rational
third = 1 % 3

whole :: Ratio Integer -> Rational
whole r = r

parts :: (Ratio Int -> Int, Ratio Int -> Int, Double -> Double -> Rational)
parts = (numerator, denominator, approxRational)

main :: IO ()
main = return (half `seq` whole third `seq` parts `seq` ())
