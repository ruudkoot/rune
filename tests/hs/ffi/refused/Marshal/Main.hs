-- E10's item 3 (results/E10/progs/Marshal.hs), for Haskell 2010: 8.4.2's marshallable foreign types in the checker. ok1
-- and ok2 are marshallable; bad1 to bad4 are refused.
module Main (main) where

import Foreign.C.Types (CInt(..))

newtype Age = Age CInt
data Box = Box CInt

foreign import ccall "abs" ok1 :: Age -> Age
foreign import ccall "abs" ok2 :: CInt -> IO CInt
foreign import ccall "abs" bad1 :: Box -> CInt
foreign import ccall "puts" bad2 :: String -> IO CInt
foreign import ccall "abs" bad3 :: CInt -> IO Box
foreign import ccall "abs" bad4 :: Integer -> CInt

main :: IO ()
main = case ok1 (Age (-3)) of Age n -> print n
