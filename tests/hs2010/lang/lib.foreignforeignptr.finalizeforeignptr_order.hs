-- rows: lib.foreignforeignptr.addforeignptrfinalizer lib.foreignforeignptr.addforeignptrfinalizerenv lib.foreignforeignptr.newforeignptr lib.foreignforeignptr.newforeignptrenv lib.foreignforeignptr.newforeignptru lib.foreignforeignptr.withforeignptr lib.foreignforeignptr.castforeignptr lib.foreignforeignptr.touchforeignptr lib.foreignforeignptr.unsafeforeignptrtoptr lib.foreignforeignptr.mallocforeignptr lib.foreignforeignptr.mallocforeignptrarray lib.foreignforeignptr.mallocforeignptrarray0 lib.foreignforeignptr.mallocforeignptrbytes lib.foreignforeignptr.inst.eqforeignptra lib.foreignforeignptr.inst.ordforeignptra lib.foreignforeignptr.inst.showforeignptra
-- Report 2010 29: Foreign.ForeignPtr. A ForeignPtr's finalizers, C's fputs and puts at their addresses (the synonyms
-- FinalizerEnvPtr and FinalizerPtr), run at finalizeForeignPtr, the newest first, once; castForeignPtr's share
-- them; one left runs when the program ends, after what main wrote (29.1.1: "the finalizer will be executed before
-- the program exits"; rhc's collector runs none earlier, the haskell2010 roadmap's D30). withForeignPtr gives the
-- address, and Eq, Ord and Show are the address's; mallocForeignPtr and its kin give memory for their sizes. GHC
-- 9.4.7 prints the same.
module Main (main) where

import Data.Int (Int32)
import Data.Word (Word8)
import Foreign.Ptr
import Foreign.ForeignPtr
import Foreign.Storable
import Foreign.Marshal.Alloc (mallocBytes)
import System.IO (hFlush, stdout)

foreign import ccall "&fputs" p_fputs :: FinalizerEnvPtr Word8 ()
foreign import ccall "&puts" p_puts :: FinalizerPtr Word8
foreign import ccall "&stdout" c_stdout :: Ptr (Ptr ())
foreign import ccall "fflush" c_fflush :: Ptr () -> IO Int32

cString :: String -> IO (Ptr Word8)
cString s = do
  p <- mallocBytes (length s + 1)
  sequence_ [pokeElemOff p i (fromIntegral (fromEnum c)) | (i, c) <- zip [0 ..] s]
  pokeElemOff p (length s) 0
  return p

-- what Haskell wrote, then the finalizers', then what C holds flushed
finalizing :: ForeignPtr a -> IO ()
finalizing fp = hFlush stdout >> finalizeForeignPtr fp >> c_fflush nullPtr >> return ()

main :: IO ()
main = do
  out <- peek c_stdout
  t1 <- cString "newForeignPtrEnv's finalizer, the oldest, last\n"
  a <- newForeignPtrEnv p_fputs t1 out
  t2 <- cString "addForeignPtrFinalizerEnv's, the newest, first\n"
  addForeignPtrFinalizerEnv p_fputs t2 a
  withForeignPtr a (\p -> return (p == out)) >>= print
  print (unsafeForeignPtrToPtr a == out)
  putStrLn "finalizeForeignPtr:"
  finalizing a
  putStrLn "and again, nothing:"
  finalizing a

  s <- cString "newForeignPtr's puts and addForeignPtrFinalizer's, at finalizeForeignPtr of castForeignPtr's"
  b <- newForeignPtr p_puts s
  addForeignPtrFinalizer p_puts b
  putStrLn "finalizeForeignPtr (castForeignPtr b):"
  finalizing (castForeignPtr b :: ForeignPtr Int32)
  finalizing b

  c <- newForeignPtr_ out
  d <- newForeignPtr_ (plusPtr out 8)
  print (a == c, a /= d, compare a d, compare d c, a < d, max a d == d)
  print (show c == show out, showsPrec 11 d "" == showsPrec 11 (plusPtr out 8 :: Ptr ()) "")

  m <- mallocForeignPtr :: IO (ForeignPtr Int32)
  withForeignPtr m (\p -> poke p 41 >> peek p) >>= print . (+ 1)
  ms <- mallocForeignPtrArray 3 :: IO (ForeignPtr Int32)
  withForeignPtr ms (\p -> mapM_ (\i -> pokeElemOff p i (fromIntegral (10 * i))) [0 .. 2] >> mapM (peekElemOff p) [0 .. 2])
    >>= print
  m0 <- mallocForeignPtrArray0 3 :: IO (ForeignPtr Int32)
  withForeignPtr m0 (\p -> pokeElemOff p 3 7 >> peekElemOff p 3) >>= print
  mb <- mallocForeignPtrBytes 8 :: IO (ForeignPtr Word8)
  withForeignPtr mb (\p -> pokeByteOff p 7 (255 :: Word8) >> peekByteOff p 7) >>= \x -> print (x :: Word8)
  touchForeignPtr mb
  finalizeForeignPtr m

  t3 <- cString "a finalizer left to the end of the program, after main\n"
  addForeignPtrFinalizerEnv p_fputs t3 c
  putStrLn "main returns"
