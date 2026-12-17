-- 8.4.3: the variable a foreign import defines has no other declaration of the top level in its module.
module Main (main) where

foreign import ccall "abs" c_abs :: Int -> Int
foreign import ccall "labs" c_abs :: Int -> Int

c_labs :: Int -> Int
c_labs = abs
foreign import ccall "labs" c_labs :: Int -> Int

main :: IO ()
main = print (c_abs 1 + c_labs 2)
