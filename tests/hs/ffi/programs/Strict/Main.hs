-- E10's item 2 (results/E10/progs/Strict.hs), for Haskell 2010: a pure import is strict in all arguments (8.4.2): the
-- argument's error comes before any call.
module Main (main) where

import Foreign.C.Types (CInt(..))
import Foreign.C.String (CString)

foreign import ccall "abs" c_abs :: CInt -> CInt
foreign import ccall "puts" pure_puts :: CString -> CInt

main :: IO ()
main = do
  print (c_abs (-3))
  print (c_abs (error "the argument, forced by the call"))
