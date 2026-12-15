-- The haskell2010 roadmap's M16 (D30's B): Foreign.ForeignPtr's finalizers, C's own functions at their addresses,
-- each run once: at finalizeForeignPtr, a ForeignPtr's newest first, and those left at the end of the program, after
-- main returns, the newest ForeignPtr first, after everything the program wrote (C's stdio flushed by the process's
-- normal exit). C's fputs is the finalizer with an environment, its text, of a ForeignPtr whose address is C's stdout;
-- puts the one without, of a ForeignPtr at its text; a wrapper's Haskell function a third. castForeignPtr shares the
-- finalizers; Eq, Ord and Show go by the address; mallocForeignPtr's memory is malloc's, its finalizer free.
module Main (main) where

import Data.Int (Int32)
import Data.Word (Word8)
import Foreign.Ptr
import Foreign.ForeignPtr
import Foreign.Storable
import Foreign.Marshal.Alloc (mallocBytes)
import System.IO (hFlush, stdout)

foreign import ccall "&puts" p_puts :: FunPtr (Ptr Word8 -> IO ())
foreign import ccall "&fputs" p_fputs :: FunPtr (Ptr Word8 -> Ptr () -> IO ())
foreign import ccall "&stdout" c_stdout :: Ptr (Ptr ())
foreign import ccall "fflush" c_fflush :: Ptr () -> IO Int32
foreign import ccall "wrapper" mkFinalizer :: (Ptr Int32 -> IO ()) -> IO (FunPtr (Ptr Int32 -> IO ()))

-- a C string of the text, malloc's
cString :: String -> IO (Ptr Word8)
cString s = do
  p <- mallocBytes (length s + 1)
  sequence_ [pokeElemOff p i (fromIntegral (fromEnum c)) | (i, c) <- zip [0 ..] s]
  pokeElemOff p (length s) 0
  return p

-- a ForeignPtr at C's stdout, whose finalizers each write their text with fputs
onStdout :: IO (ForeignPtr ())
onStdout = peek c_stdout >>= newForeignPtr_

says :: ForeignPtr () -> String -> IO ()
says fp text = cString (text ++ "\n") >>= \s -> addForeignPtrFinalizerEnv p_fputs s fp

-- Haskell's output written, a ForeignPtr finalized, C's written
finalizing :: ForeignPtr a -> IO ()
finalizing fp = hFlush stdout >> finalizeForeignPtr fp >> c_fflush nullPtr >> return ()

main :: IO ()
main = do
  a <- onStdout
  a `says` "a: added first, run last"
  a `says` "a: added second"
  a `says` "a: added last, run first"
  putStrLn "finalizeForeignPtr a:"
  finalizing a
  putStrLn "finalizeForeignPtr a again, nothing:"
  finalizing a

  b <- cString "b: puts of b's own address, at finalizeForeignPtr of castForeignPtr b" >>= newForeignPtr p_puts
  putStrLn "finalizeForeignPtr (castForeignPtr b), then b, nothing:"
  finalizing (castForeignPtr b :: ForeignPtr Int32)
  finalizing b

  c <- onStdout
  c `says` "c: the oldest ForeignPtr's at the end, its first finalizer, last"
  c `says` "c: its second finalizer, before its first"
  _ <- cString "d: puts, at the end" >>= newForeignPtr p_puts
  t <- cString "e: newForeignPtrEnv's, at the end\n"
  _ <- peek c_stdout >>= newForeignPtrEnv p_fputs t
  f <- mkFinalizer (\_ -> putStrLn "f: a wrapper's Haskell finalizer, at the end, the first that writes")
  _ <- newForeignPtr f nullPtr

  m <- mallocForeignPtr :: IO (ForeignPtr Int32)
  withForeignPtr m (\p -> poke p 7 >> peek p) >>= \v -> putStrLn ("mallocForeignPtr holds " ++ show v)
  w <- mkFinalizer (\p -> peek p >>= \v -> putStrLn ("m: the wrapper's finalizer, of " ++ show v ++ ", before free"))
  addForeignPtrFinalizer w m
  putStrLn "finalizeForeignPtr m:"
  finalizing m
  ms <- mallocForeignPtrArray 4 :: IO (ForeignPtr Int32)
  ms0 <- mallocForeignPtrArray0 4 :: IO (ForeignPtr Int32)
  mb <- mallocForeignPtrBytes 16 :: IO (ForeignPtr Word8)
  withForeignPtr ms (\p -> mapM_ (\i -> pokeElemOff p i (fromIntegral (i * i))) [0 .. 3] >> mapM (peekElemOff p) [0 .. 3])
    >>= print
  print (ms == ms, ms == ms0, compare ms ms == EQ, castForeignPtr ms == (castForeignPtr ms :: ForeignPtr Word8),
         show ms == show (unsafeForeignPtrToPtr ms), unsafeForeignPtrToPtr mb /= nullPtr)
  touchForeignPtr ms
  putStrLn "main returns"
