-- Report 2010 38, as 98's 14.1: showIntAtBase is an error on a negative number.
-- Written by hand from 98's lib.r.numeric.showintatbase.neg_error: 2010's chapter 38 gives prose where 98's 14 gave the code that rhc's Numeric is.
module Main (main) where

import Data.Char
import Numeric

main :: IO ()
main = do
  putStrLn "before"
  putStrLn (showIntAtBase 10 intToDigit (-5 :: Int) "")
