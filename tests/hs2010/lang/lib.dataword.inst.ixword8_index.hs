-- Report 2010 19 and 23: Word8's Ix: index inside the bounds, then outside them, an error that ends the program.
module Main (main) where

import Data.Word (Word8)
import Data.Ix (index, range)

main :: IO ()
main = do
  print (index (1, 5 :: Word8) 5, range (253, 255 :: Word8))
  print (index (1, 5 :: Word8) 6)
