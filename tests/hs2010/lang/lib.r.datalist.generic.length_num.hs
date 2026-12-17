-- rows: lib.datalist.genericlength
-- Report 2010 20.8: genericLength :: Num i => [b] -> i (98's code had Integral), at Rational, 4.5.5's own example
-- among them, at Double and at Float, and still at Integer. Written by hand from 98's lib.r.list.generic.length_num.
module Main (main) where

import Data.List
import Data.Ratio
len1 = genericLength "Hello"
len2 = (2 * len1) :: Rational

main :: IO ()
main = do
  print len2
  print (genericLength "abc" :: Double, genericLength "" :: Float, genericLength [(), ()] / (4 :: Double))
  print (genericLength "ab" + (1 % 2 :: Rational), genericLength [1 .. 10 :: Int] :: Integer)
