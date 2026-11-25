-- rows: R48
-- Report 4.5.5: genericLength :: Num a => [b] -> a, the type List's has in 98 mode (R48, the haskell2010 roadmap's
-- D13a), at Rational, 4.5.5's own example among them, at Double and at Float, and still at Integer.
module Main (main) where

import List
import Ratio

len1 = genericLength "Hello"
len2 = (2 * len1) :: Rational

main :: IO ()
main = do
  print len2
  print (genericLength "abc" :: Double, genericLength "" :: Float, genericLength [(), ()] / (4 :: Double))
  print (genericLength "ab" + (1 % 2 :: Rational), genericLength [1 .. 10 :: Int] :: Integer)
