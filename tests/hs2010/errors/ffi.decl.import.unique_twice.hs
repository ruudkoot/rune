-- Report 8.4.3: the variable a foreign import defines has no other declaration of the top level in its module.
module Main (main) where

foreign import ccall "stdlib.h labs" c_labs :: Int -> Int
foreign import ccall "stdlib.h llabs" c_labs :: Int -> Int

main :: IO ()
main = print (c_labs 1)
