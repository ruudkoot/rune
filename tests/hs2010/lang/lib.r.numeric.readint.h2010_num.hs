-- rows: lib.numeric.readint.h2010 lib.numeric.readdec.h2010 lib.numeric.readoct.h2010 lib.numeric.readhex.h2010 lib.r.numeric.readdec.h2010 lib.r.numeric.readoct.h2010 lib.r.numeric.readhex.h2010
-- Report 2010 38: readInt, readDec, readOct and readHex read an unsigned number of any Num type (98's code asked for
-- an Integral one): at Double, Rational and Integer, hexadecimal in either case, the rest of the input left.
module Main (main) where

import Data.Char (digitToInt)
import Data.Ratio ((%))
import Numeric (readInt, readDec, readOct, readHex)

main :: IO ()
main = do
  print (readDec "1234 rest" :: [(Double, String)], readOct "777" :: [(Double, String)], readHex "fF" :: [(Double, String)])
  print (readHex "10" :: [(Rational, String)], readDec "-1" :: [(Double, String)], readOct "8" :: [(Integer, String)])
  print (readInt 3 (`elem` "012") digitToInt "1201z" :: [(Double, String)], readInt 2 (`elem` "01") digitToInt "110" :: [(Rational, String)])
  print (map fst (readDec "4" :: [(Double, String)]) == [4], (fst . head) (readHex "a" :: [(Rational, String)]) == 10 % 1)
