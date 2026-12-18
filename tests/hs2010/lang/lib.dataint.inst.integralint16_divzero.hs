-- Report 2010 18: Int16's Integral: div and mod as for Int, and a division by zero an error that ends the program.
module Main (main) where

import Data.Int (Int16)

main :: IO ()
main = do
  print (div 7 (2 :: Int16), mod (-7) (2 :: Int16), divMod (-32768) (7 :: Int16))
  print (div 5 (0 :: Int16))
