-- The haskell2010 roadmap's M16 (D30): a program whose modules include Foreign.ForeignPtr, a finalizer of which runs
-- at the end of the program, after what main wrote.
module Main (main) where

import Foreign.Ptr (Ptr, FunPtr, nullPtr)
import Foreign.ForeignPtr (newForeignPtr)

foreign import ccall "wrapper" mkFinalizer :: (Ptr () -> IO ()) -> IO (FunPtr (Ptr () -> IO ()))

main :: IO ()
main = do
  f <- mkFinalizer (\_ -> putStrLn "the finalizer, at the end")
  _ <- newForeignPtr f nullPtr
  putStrLn "main returns"
