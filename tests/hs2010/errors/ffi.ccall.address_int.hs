-- Report 8.5.1: an `&` import, the address of a C entity, has the type Ptr a or FunPtr a.
module Main (main) where

foreign import ccall "stdlib.h &labs" p_labs :: Int

main :: IO ()
main = print p_labs
