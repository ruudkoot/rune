-- Haskell 2010's Int64 and Word64 (8.4.2's basic foreign types) as M14 makes them, a Word64's 64 bits: rhc passes the
-- integral types an Int holds, 63 bits, and refuses these in the checker rather than lower them wrong. Compiled over
-- share/rhc alone (`plain`): the sliver's Data.Int has an Int64 of an Int.
module Main (main) where

import Data.Int (Int64)
import Data.Word (Word64)

foreign import ccall "stdlib.h llabs" llabs64 :: Int64 -> Int64
foreign import ccall "stdlib.h atoll" atoll :: Int -> IO Word64

main :: IO ()
main = print (llabs64 (-1))
