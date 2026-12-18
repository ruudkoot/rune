-- Report 8.4.2: a foreign function's result is (), a marshallable foreign type, or IO of either; a String is none.
module Main (main) where

foreign import ccall "stdlib.h getenv" c_getenv :: Int -> IO String

main :: IO ()
main = c_getenv 0 >>= putStrLn
