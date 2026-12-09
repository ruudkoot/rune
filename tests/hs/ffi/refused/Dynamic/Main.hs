-- 8.5.1: a dynamic stub has the type FunPtr ft -> ft, ft a foreign type; its first argument is the function pointer
-- of the very type it makes.
module Main (main) where

import Foreign.Ptr (Ptr, FunPtr)

foreign import ccall "dynamic" ok :: FunPtr (Int -> IO Int) -> Int -> IO Int
foreign import ccall "dynamic" bad1 :: Int -> Int
foreign import ccall "dynamic" bad2 :: FunPtr (Int -> Int) -> Double -> Int
foreign import ccall "dynamic" bad3 :: Ptr (Int -> Int) -> Int -> Int

main :: IO ()
main = return ()
