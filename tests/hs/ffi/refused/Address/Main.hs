-- 8.5.1: an `&` import has the type Ptr a or FunPtr a, and nothing else.
module Main (main) where

import Foreign.Ptr (Ptr, FunPtr)

foreign import ccall "&errno" a1 :: Ptr Int
foreign import ccall "&abs" a2 :: FunPtr (Int -> Int)
foreign import ccall "&abs" bad1 :: Int
foreign import ccall "&abs" bad2 :: Int -> Int
foreign import ccall "&environ" bad3 :: IO (Ptr Int)

main :: IO ()
main = print (bad1 + bad2 2) >> bad3 >> return ()
