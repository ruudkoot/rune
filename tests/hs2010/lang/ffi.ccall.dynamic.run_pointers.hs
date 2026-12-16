-- rows: ffi.ccall.wrapper.run
-- Report 8.5.1: a dynamic stub calls the C function a FunPtr points to: one an `&` import gives (labs's address),
-- and one a wrapper made of a Haskell function, called back through its pointer.
module Main (main) where

import Foreign.Ptr (FunPtr)

foreign import ccall "stdlib.h &labs" p_labs :: FunPtr (Int -> Int)
foreign import ccall "dynamic" callPure :: FunPtr (Int -> Int) -> Int -> Int
foreign import ccall "wrapper" mkAction :: (Int -> IO Int) -> IO (FunPtr (Int -> IO Int))
foreign import ccall "dynamic" callAction :: FunPtr (Int -> IO Int) -> Int -> IO Int

main :: IO ()
main = do
  print (callPure p_labs (-17))
  f <- mkAction (\n -> putStrLn ("called back with " ++ show n) >> return (2 * n))
  r <- callAction f 21
  print r
