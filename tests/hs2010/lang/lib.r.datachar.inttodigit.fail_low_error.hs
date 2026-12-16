-- Report 19: intToDigit fails unless its argument is in the range 0..15: -1.
module Main (main) where

import Data.Char as Char

main :: IO ()
main = do
  putStrLn "before"
  print (intToDigit (-1))
