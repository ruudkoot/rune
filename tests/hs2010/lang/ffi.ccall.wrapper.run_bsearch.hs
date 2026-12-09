-- Report 8.5.1: a wrapper makes a Haskell function a C function pointer, which C calls during the call it was given
-- to: bsearch of one element calls its comparator once, with the key and the element.
module Main (main) where

import Foreign.Ptr (Ptr, FunPtr)

type Compare = Ptr Int -> Ptr Int -> IO Int

foreign import ccall "wrapper" mkCompare :: Compare -> IO (FunPtr Compare)
foreign import ccall "stdlib.h bsearch" c_bsearch :: Ptr Int -> Ptr Int -> Int -> Int -> FunPtr Compare -> IO (Ptr Int)
foreign import ccall "stdlib.h malloc" c_malloc :: Int -> IO (Ptr Int)

main :: IO ()
main = do
  key <- c_malloc 8
  base <- c_malloc 8
  cmp <- mkCompare (\_ _ -> putStrLn "the comparator ran" >> return 0)
  _ <- c_bsearch key base 1 8 cmp
  putStrLn "bsearch returned"
