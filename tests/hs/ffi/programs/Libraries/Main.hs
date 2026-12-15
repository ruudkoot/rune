-- 8.5.1's static import of a library's symbol where rhc's options name the library (the haskell2010 roadmap's D27,
-- G02): zlib's crc32, which is in no library the VM itself loads, found in the one `--foreign-library libz.so.1`
-- names; abs, found in the program's own namespace first; and a symbol neither has, an IOError.
module Main (main) where

import Foreign.Marshal.Alloc
import Foreign.C.Types (CInt(..))
import Foreign.C.String (CString, newCString)
import System.IO.Error (catch)
import System.IO (hFlush, stdout)

foreign import ccall "zlib.h crc32" crc32 :: Int -> CString -> CInt -> IO Int
foreign import ccall "stdlib.h abs" cAbs :: CInt -> CInt
foreign import ccall "rhc_no_such_symbol" missing :: IO CInt

main :: IO ()
main = do
  s <- newCString "abc"
  c <- crc32 0 s 3
  free s
  putStrLn ("crc32 of abc: " ++ show c ++ " (891568578)")
  putStrLn ("abs: " ++ show (cAbs (-5)))
  hFlush stdout
  n <- missing `catch` \e -> putStrLn ("missing: " ++ show e) >> return (-1)
  putStrLn ("missing gave " ++ show n)
