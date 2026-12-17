-- Report 2010 23: Word32's toEnum takes an Int in Word32's range and is an error outside it, which ends the program
-- (base 4.3's text on stderr).
module Main (main) where

import Data.Word (Word32)

main :: IO ()
main = do
  print (toEnum 7 :: Word32, toEnum 4294967295 :: Word32)
  print (toEnum (-1) :: Word32)
