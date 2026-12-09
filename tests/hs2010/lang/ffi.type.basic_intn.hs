-- rows: ffi.type.basic
-- Report 8.4.2: Data.Int's Int8, Int16 and Int32 and Data.Word's Word8, Word16 and Word32 are basic foreign types,
-- passed to C and back at their widths: C's abs at each signed width (an int8_t of -5 as an int), htons and htonl
-- swapping a uint16_t's and a uint32_t's bytes, and toupper of a Word8 through C's int. (Int64 and Word64 rhc does
-- not pass yet: tests/hs/ffi/refused/Int64.)
module Main (main) where

import Data.Int (Int8, Int16, Int32)
import Data.Word (Word8, Word16, Word32)

foreign import ccall "stdlib.h abs" abs8 :: Int8 -> Int8
foreign import ccall "stdlib.h abs" abs16 :: Int16 -> Int16
foreign import ccall "stdlib.h abs" abs32 :: Int32 -> Int32
foreign import ccall "arpa/inet.h htons" htons :: Word16 -> Word16
foreign import ccall "arpa/inet.h htonl" htonl :: Word32 -> Word32
foreign import ccall "ctype.h toupper" toupper8 :: Word8 -> Word8

main :: IO ()
main = do
  print (abs8 (-5), abs16 (-300), abs32 (-70000))
  print (htons 258, htonl 16909060)
  print (toupper8 97)
