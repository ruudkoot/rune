-- rows: lib.databits.inst.bitsintptr lib.databits.inst.bitswordptr lib.foreignptr.alignptr lib.foreignptr.castfunptr lib.foreignptr.castfunptrtoptr lib.foreignptr.castptr lib.foreignptr.castptrtofunptr lib.foreignptr.freehaskellfunptr lib.foreignptr.inst.bitsintptr lib.foreignptr.inst.bitswordptr lib.foreignptr.inst.boundedintptr lib.foreignptr.inst.boundedwordptr lib.foreignptr.inst.enumintptr lib.foreignptr.inst.enumwordptr lib.foreignptr.inst.eqfunptra lib.foreignptr.inst.eqintptr lib.foreignptr.inst.eqptra lib.foreignptr.inst.eqwordptr lib.foreignptr.inst.integralintptr lib.foreignptr.inst.integralwordptr lib.foreignptr.inst.numintptr lib.foreignptr.inst.numwordptr lib.foreignptr.inst.ordfunptra lib.foreignptr.inst.ordintptr lib.foreignptr.inst.ordptra lib.foreignptr.inst.ordwordptr lib.foreignptr.inst.readintptr lib.foreignptr.inst.readwordptr lib.foreignptr.inst.realintptr lib.foreignptr.inst.realwordptr lib.foreignptr.inst.showfunptra lib.foreignptr.inst.showintptr lib.foreignptr.inst.showptra lib.foreignptr.inst.showwordptr lib.foreignptr.inst.storablefunptra lib.foreignptr.inst.storableintptr lib.foreignptr.inst.storableptra lib.foreignptr.inst.storablewordptr lib.foreignptr.intptrtoptr lib.foreignptr.minusptr lib.foreignptr.nullfunptr lib.foreignptr.nullptr lib.foreignptr.plusptr lib.foreignptr.ptrtointptr lib.foreignptr.ptrtowordptr lib.foreignptr.wordptrtoptr
-- Report 2010 35 (and 15's Bits, 37's Storable at the pointers' types): Foreign.Ptr's operations over D29's addresses
-- (the haskell2010 roadmap's M16). nullPtr and nullFunPtr are address 0, shown as base shows a 64-bit address;
-- plusPtr, minusPtr and alignPtr are address arithmetic, p2 == p1 `plusPtr` (p2 `minusPtr` p1); a cast keeps the
-- address; Eq and Ord compare addresses; IntPtr and WordPtr convert to and from a Ptr losslessly, with their
-- instances; a Ptr, a FunPtr, an IntPtr and a WordPtr stored and read back; a wrapper's FunPtr called through a
-- dynamic import, then freed by freeHaskellFunPtr. GHC 9.4.7 prints the same.
module Main (main) where

import Data.Bits
import Data.Int (Int64)
import Data.Word (Word64)
import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc (mallocBytes, free)

foreign import ccall "wrapper" mkAct :: (Int -> IO Int) -> IO (FunPtr (Int -> IO Int))
foreign import ccall "dynamic" callAct :: FunPtr (Int -> IO Int) -> Int -> IO Int

main :: IO ()
main = do
  -- 35.1: null, casts, arithmetic, Eq, Ord, Show
  let p0 = nullPtr :: Ptr Int
      p1 = p0 `plusPtr` 4100 :: Ptr Int
  print (p0, p1, castPtr p1 :: Ptr Char)
  print (p1 `minusPtr` p0, p0 `minusPtr` p1, p0 `plusPtr` (p1 `minusPtr` p0) == p1)
  print (alignPtr p1 8, alignPtr p1 4 == p1, alignPtr (p1 `plusPtr` 1) 16 `minusPtr` p0)
  print (p0 == p1, p0 /= p1, compare p0 p1, p1 < p0, max p0 p1 == p1, p0 == castPtr (castPtr p0 :: Ptr ()))
  print (nullPtr `plusPtr` (-1) :: Ptr ())
  -- 35.2: function pointers
  let f0 = nullFunPtr :: FunPtr (IO ())
  print (f0, castFunPtr f0 == (nullFunPtr :: FunPtr Int), castPtrToFunPtr p1 :: FunPtr (IO ()))
  print (castFunPtrToPtr (castPtrToFunPtr p1 :: FunPtr (IO ())) == (castPtr p1 :: Ptr ()), compare f0 (castPtrToFunPtr p1))
  act <- mkAct (\n -> return (n * 3 + 1))
  r <- callAct act 13
  print (r, act /= nullFunPtr)
  freeHaskellFunPtr act
  -- 35.3: IntPtr and WordPtr
  let i = ptrToIntPtr p1
      w = ptrToWordPtr p1
      m = ptrToIntPtr (nullPtr `plusPtr` (-8) :: Ptr ())
  print (i, w, m, intPtrToPtr m `plusPtr` 8 == (nullPtr :: Ptr ()), wordPtrToPtr w == p1, intPtrToPtr i == p1)
  print (i + 1, i - 5000, i * 2, negate i, abs m, signum m, fromInteger 7 :: IntPtr)
  print (w + 1, w - 5000, w * 2, negate (1 :: WordPtr), abs w, signum w)
  print (minBound :: IntPtr, maxBound :: IntPtr, minBound :: WordPtr, maxBound :: WordPtr)
  print (toRational i, toRational w, toInteger m, toInteger w, fromIntegral w + (1 :: Int64))
  print (quotRem m 3, divMod m 3, quot w 7, rem w 7, div w 7, mod w 7)
  print (succ i, pred w, fromEnum i, toEnum 9 :: WordPtr, [i .. i + 2], take 3 [w, w + 4 ..])
  print (read "-42" :: IntPtr, read "42" :: WordPtr, reads "17 rest" :: [(IntPtr, String)])
  print (i .&. 255, i .|. 1, xor i 4100, complement m, shiftL i 4, shiftR m 2, rotate w 60)
  print (testBit i 2, bit 5 :: IntPtr, bitSize i, bitSize w, isSigned i, isSigned w, setBit w 63, clearBit m 3)
  print (i == i, i < ptrToIntPtr p0, compare w (ptrToWordPtr p0), m < 0)
  -- the pointers' Storable instances
  buf <- mallocBytes 32 :: IO (Ptr ())
  poke (castPtr buf) p1
  pokeByteOff buf 8 (castPtrToFunPtr p1 :: FunPtr (IO ()))
  pokeByteOff buf 16 m
  pokeElemOff (castPtr buf) 3 w
  a <- peek (castPtr buf) :: IO (Ptr Int)
  b <- peekByteOff buf 8 :: IO (FunPtr (IO ()))
  c <- peekByteOff buf 16 :: IO IntPtr
  d <- peekElemOff (castPtr buf) 3 :: IO WordPtr
  print (a == p1, castFunPtrToPtr b == (castPtr p1 :: Ptr ()), c, d)
  print (sizeOf p1, alignment p1, sizeOf f0, alignment f0, sizeOf i, alignment i, sizeOf w, alignment w)
  free buf
