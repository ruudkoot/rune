-- The haskell2010 roadmap's M16 (D30's B): a ForeignPtr's finalizers run when main raises an exception no handler
-- takes, after what the program wrote, before the error ends the program with status 1. An error's exception, which
-- the Prelude's catch does not see (R36), and one a finalizer raises, which the end of the program drops; C's fputs
-- the finalizer, its text the environment, of a ForeignPtr at C's stdout.
module Main (main) where

import Data.Word (Word8)
import Foreign.Ptr
import Foreign.ForeignPtr
import Foreign.Storable
import Foreign.Marshal.Alloc (mallocBytes)

foreign import ccall "&fputs" p_fputs :: FunPtr (Ptr Word8 -> Ptr () -> IO ())
foreign import ccall "&stdout" c_stdout :: Ptr (Ptr ())
foreign import ccall "wrapper" mkFinalizer :: (Ptr () -> IO ()) -> IO (FunPtr (Ptr () -> IO ()))

cString :: String -> IO (Ptr Word8)
cString s = do
  p <- mallocBytes (length s + 1)
  sequence_ [pokeElemOff p i (fromIntegral (fromEnum c)) | (i, c) <- zip [0 ..] s]
  pokeElemOff p (length s) 0
  return p

says :: ForeignPtr () -> String -> IO ()
says fp text = cString (text ++ "\n") >>= \s -> addForeignPtrFinalizerEnv p_fputs s fp

main :: IO ()
main = do
  out <- peek c_stdout
  a <- newForeignPtr_ out
  a `says` "a: after the error, the oldest's, last"
  raising <- mkFinalizer (\_ -> ioError (userError "a finalizer's, dropped"))
  addForeignPtrFinalizer raising a
  a `says` "a: before the finalizer that raises"
  b <- newForeignPtr_ out
  b `says` "b: after the error, first"
  putStrLn "main raises"
  error "boom in main"
  putStrLn "WRONG: after the error"
