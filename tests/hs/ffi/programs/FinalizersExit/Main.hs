-- The haskell2010 roadmap's M16 (D30's B): a ForeignPtr's finalizers run when exitWith ends the program, after what
-- the program wrote, the newest ForeignPtr's first, before the status it gives, and those finalizeForeignPtr ran are
-- not run again. C's fputs is the finalizer, its text the environment, of a ForeignPtr at C's stdout.
module Main (main) where

import Data.Int (Int32)
import Data.Word (Word8)
import Foreign.Ptr
import Foreign.ForeignPtr
import Foreign.Storable
import Foreign.Marshal.Alloc (mallocBytes)
import System.Exit (exitWith, ExitCode(ExitFailure))
import System.IO (hFlush, stdout)

foreign import ccall "&fputs" p_fputs :: FunPtr (Ptr Word8 -> Ptr () -> IO ())
foreign import ccall "&stdout" c_stdout :: Ptr (Ptr ())
foreign import ccall "fflush" c_fflush :: Ptr () -> IO Int32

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
  a `says` "a: at exitWith, last"
  b <- newForeignPtr_ out
  b `says` "b: at finalizeForeignPtr, and not again at exitWith"
  hFlush stdout
  finalizeForeignPtr b
  _ <- c_fflush nullPtr
  c <- newForeignPtr_ out
  c `says` "c: at exitWith, first"
  putStrLn "exitWith (ExitFailure 3)"
  _ <- exitWith (ExitFailure 3)
  putStrLn "WRONG: after exitWith"
