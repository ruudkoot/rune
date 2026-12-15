-- rows: lib.foreignmarshalalloc.alloca lib.foreignmarshalalloc.allocabytes lib.foreignmarshalalloc.finalizerfree lib.foreignmarshalalloc.free lib.foreignmarshalalloc.malloc lib.foreignmarshalalloc.mallocbytes lib.foreignmarshalalloc.realloc lib.foreignmarshalalloc.reallocbytes
-- Report 2010 31: Foreign.Marshal.Alloc. malloc, mallocBytes, realloc and reallocBytes are C's (the haskell2010
-- roadmap's G19): a block written and read, its contents kept by realloc up to the smaller size, reallocBytes of 0
-- freeing it and giving nullPtr, and an allocation that fails giving nullPtr, as 31 says (base raises an IOError);
-- free is C's free, and finalizerFree its address, called here through a dynamic import. alloca and allocaBytes give
-- the action a block sized and aligned for the type, and pass on what the action raises. GHC 9.4.7 prints the same,
-- but at the failing allocation, which it raises.
module Main (main) where

import Data.Int (Int16, Int64)
import Data.Word (Word8)
import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc
import System.IO.Error (catch, ioeGetErrorString)

foreign import ccall "dynamic" callFree :: FunPtr (Ptr a -> IO ()) -> Ptr a -> IO ()

main :: IO ()
main = do
  p <- malloc :: IO (Ptr Int64)
  poke p (-5)
  peek p >>= print
  q <- mallocBytes 4 :: IO (Ptr Int16)
  pokeElemOff q 0 300
  pokeElemOff q 1 (-300)
  r <- reallocBytes q 64
  mapM (peekElemOff r) [0, 1] >>= print
  s <- realloc r :: IO (Ptr Word8)
  peek s >>= print
  t <- reallocBytes (castPtr s) 0 :: IO (Ptr Word8)
  print (t == nullPtr)
  u <- reallocBytes nullPtr 8 :: IO (Ptr Int64)
  poke u 99 >> peek u >>= print
  free u
  callFree finalizerFree p
  print (finalizerFree == (nullFunPtr :: FunPtr (Ptr () -> IO ())))
  big <- mallocBytes maxBound :: IO (Ptr ())
  print (big == nullPtr)
  n <- alloca (\x -> poke x (7 :: Int64) >> peek x >>= \v ->
                     return (v, x /= nullPtr, alignPtr x (alignment v) == x))
  print n
  m <- allocaBytes 16 (\x -> pokeByteOff x 12 (42 :: Int16) >> peekByteOff x 12 :: IO Int16)
  print m
  allocaBytes 8 (\_ -> ioError (userError "raised in allocaBytes")) `catch` (putStrLn . ioeGetErrorString)
  allocaBytes 0 (\x -> print (x /= nullPtr))
