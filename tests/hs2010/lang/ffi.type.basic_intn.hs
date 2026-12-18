-- rows: ffi.type.basic
-- Report 8.4.2: Data.Int's Int8 to Int64 and Data.Word's Word8 to Word64 are basic foreign types, passed to C and
-- back at their widths: C's abs at each signed width (an int8_t of -5 as an int), llabs of an Int64 past the 63 bits
-- of rhc's Int, htons and htonl swapping a uint16_t's and a uint32_t's bytes, toupper of a Word8 through C's int,
-- and getauxval's Word64 (AT_PAGESZ, 6: Linux's page of 4096 bytes on x86-64).
module Main (main) where

import Data.Int (Int8, Int16, Int32, Int64)
import Data.Word (Word8, Word16, Word32, Word64)

foreign import ccall "stdlib.h abs" abs8 :: Int8 -> Int8
foreign import ccall "stdlib.h abs" abs16 :: Int16 -> Int16
foreign import ccall "stdlib.h abs" abs32 :: Int32 -> Int32
foreign import ccall "arpa/inet.h htons" htons :: Word16 -> Word16
foreign import ccall "arpa/inet.h htonl" htonl :: Word32 -> Word32
foreign import ccall "ctype.h toupper" toupper8 :: Word8 -> Word8
foreign import ccall "stdlib.h llabs" llabs :: Int64 -> Int64
foreign import ccall "sys/auxv.h getauxval" getauxval :: Word64 -> Word64

main :: IO ()
main = do
  print (abs8 (-5), abs16 (-300), abs32 (-70000))
  print (htons 258, htonl 16909060)
  print (toupper8 97)
  print (llabs (-9000000000000000000), llabs (minBound + 1), getauxval 6)
