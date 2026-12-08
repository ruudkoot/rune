-- Report 2010 18: Int8's Enum is bounded (6.3.4's rules for bounded Int hold for Int8 to Int64): succ of a value
-- below maxBound, then of maxBound, which is an error that ends the program (base 4.3's text on stderr).
module Main (main) where

import Data.Int (Int8)

main :: IO ()
main = do
  print (succ 126 :: Int8, pred (-127) :: Int8)
  print (succ (maxBound :: Int8))
