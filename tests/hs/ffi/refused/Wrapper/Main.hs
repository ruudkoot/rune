-- 8.5.1: a wrapper stub has the type ft -> IO (FunPtr ft), ft a foreign type.
module Main (main) where

import Foreign.Ptr (FunPtr)

foreign import ccall "wrapper" ok :: (Int -> IO Int) -> IO (FunPtr (Int -> IO Int))
foreign import ccall "wrapper" bad1 :: (Int -> Int) -> FunPtr (Int -> Int)
foreign import ccall "wrapper" bad2 :: (Int -> Int) -> IO (FunPtr (Double -> Int))
foreign import ccall "wrapper" bad3 :: (Integer -> Int) -> IO (FunPtr (Integer -> Int))

main :: IO ()
main = return ()
