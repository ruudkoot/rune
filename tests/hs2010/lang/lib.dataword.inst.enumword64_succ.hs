-- Report 2010 23: Word64's Enum is bounded: succ of a value below maxBound, then of maxBound, which is an error that
-- ends the program (base 4.3's text on stderr).
module Main (main) where

import Data.Word (Word64)

main :: IO ()
main = do
  print (succ (maxBound - 1 :: Word64), pred (1 :: Word64))
  print (succ (maxBound :: Word64))
