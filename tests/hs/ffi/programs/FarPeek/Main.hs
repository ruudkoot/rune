-- E10's FarPeek (results/E10/progs/FarPeek.hs), for Haskell 2010 and D29's addresses: a pointer C returns is an address
-- of no known extent, and a peek a gigabyte past getenv's string is C's undefined behaviour, as in any Haskell (35, 37):
-- here a segmentation fault, status 139, compiled and on Core's interpreter alike (docs/rhc.md).
module Main (main) where

import Foreign.Ptr
import Foreign.Storable
import Foreign.C.Types (CInt(..), CChar(..))
import Foreign.C.String (CString, newCString)
import System.IO (hFlush, stdout)

foreign import ccall "getenv" c_getenv :: CString -> IO (Ptr CChar)

main :: IO ()
main = do
  name <- newCString "PATH"
  p <- c_getenv name
  _ <- peekElemOff (castPtr p) 1 :: IO CInt
  putStrLn "a peek just past getenv's string: read, no bounds"
  hFlush stdout
  w <- peekElemOff (castPtr p) 250000000 :: IO CInt
  putStrLn ("a peek a gigabyte past it: read " ++ show w)
