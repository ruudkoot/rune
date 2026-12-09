-- Report 8.4.2: an argument of a foreign function is of a marshallable foreign type; Integer is none.
module Main (main) where

foreign import ccall "stdlib.h labs" c_labs :: Integer -> Int

main :: IO ()
main = print (c_labs 1)
