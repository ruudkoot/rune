-- Report 8.5.1: a wrapper stub has the type ft -> IO (FunPtr ft); one outside IO is refused.
module Main (main) where

import Foreign.Ptr (FunPtr)

foreign import ccall "wrapper" mk :: (Int -> Int) -> FunPtr (Int -> Int)

main :: IO ()
main = return ()
