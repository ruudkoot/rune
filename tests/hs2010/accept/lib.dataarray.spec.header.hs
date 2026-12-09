-- rows: N11
-- Report 2010 14.6: the code of Data.Array is headed `module Array ( module Data.Ix, ... )`, 98's name, which rhc
-- reads as `module Data.Array` (reading N11, overlay ov.array.header): an import of Data.Array alone brings the Ix
-- class and its methods, which it exports as module Data.Ix.
module Main (main) where

import Data.Array

bounds' :: ((Int, Int), (Int, Int))
bounds' = ((0, 0), (1, 2))

main :: IO ()
main = do
  let a = listArray bounds' [1 ..] :: Array (Int, Int) Int
  print (range bounds', index bounds' (1, 1), inRange bounds' (2, 0), rangeSize bounds', a ! (1, 2))
