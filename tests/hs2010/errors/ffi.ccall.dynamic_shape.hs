-- Report 8.5.1: a dynamic stub has the type FunPtr ft -> ft: the pointer's own function type, here not Double's.
module Main (main) where

import Foreign.Ptr (FunPtr)

foreign import ccall "dynamic" call :: FunPtr (Int -> Int) -> Double -> Int

main :: IO ()
main = return ()
