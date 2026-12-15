-- rows: lib.datachar.inst.storablechar lib.dataint.inst.storableint lib.dataint.inst.storableint16 lib.dataint.inst.storableint32 lib.dataint.inst.storableint64 lib.dataint.inst.storableint8 lib.dataword.inst.storableword lib.dataword.inst.storableword16 lib.dataword.inst.storableword32 lib.dataword.inst.storableword64 lib.dataword.inst.storableword8 lib.foreignstorable.alignment lib.foreignstorable.inst.storablebool lib.foreignstorable.inst.storablechar lib.foreignstorable.inst.storabledouble lib.foreignstorable.inst.storablefloat lib.foreignstorable.inst.storablefunptra lib.foreignstorable.inst.storableint lib.foreignstorable.inst.storableint16 lib.foreignstorable.inst.storableint32 lib.foreignstorable.inst.storableint64 lib.foreignstorable.inst.storableint8 lib.foreignstorable.inst.storableintptr lib.foreignstorable.inst.storableptra lib.foreignstorable.inst.storableword lib.foreignstorable.inst.storableword16 lib.foreignstorable.inst.storableword32 lib.foreignstorable.inst.storableword64 lib.foreignstorable.inst.storableword8 lib.foreignstorable.inst.storablewordptr lib.foreignstorable.peek lib.foreignstorable.peekbyteoff lib.foreignstorable.peekelemoff lib.foreignstorable.poke lib.foreignstorable.pokebyteoff lib.foreignstorable.pokeelemoff lib.foreignstorable.sizeof
-- Report 2010 37 (and 16, 18 and 23's Storable instances): Foreign.Storable's class and its instances for the
-- Prelude's basic types, Int8 to Int64, Word8 to Word64, Ptr, FunPtr, IntPtr and WordPtr over D29's addresses (the
-- haskell2010 roadmap's M16): sizes and alignments base's on x86-64; each value poked and peeked back by peek,
-- peekElemOff and peekByteOff; the bytes little-endian; a type's narrowing through another's bytes; and the lead's
-- ruling on the 63-bit Int and Word (docs/rhc.md): a peek of 64 stored bits wraps modulo 2^63, a poke writes the
-- 63-bit value sign-extended (zero-extended for Word), so that poke then peek is the identity. GHC 9.4.7 prints the
-- same, but for the ruling's lines, where GHC's 64-bit Int holds the 64 bits.
module Main (main) where

import Data.Int (Int8, Int16, Int32, Int64)
import Data.Word (Word, Word8, Word16, Word32, Word64)
import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc (mallocBytes, free)

foreign import ccall "string.h memcpy" memcpy :: Ptr a -> Ptr b -> Word64 -> IO (Ptr a)

-- a value poked at element 1 of p, then peeked by each of the three ways
roundTrip :: (Storable a, Show a) => Ptr a -> a -> IO ()
roundTrip p x = do
  pokeElemOff p 1 x
  a <- peekElemOff p 1
  b <- peekByteOff p (sizeOf x)
  c <- peek (p `plusPtr` sizeOf x)
  print (sizeOf x, alignment x, x, map show [a, b, c] == replicate 3 (show x))

bytes :: Ptr a -> Int -> IO [Word8]
bytes p n = mapM (peekByteOff p) [0 .. n - 1]

main :: IO ()
main = do
  buf <- mallocBytes 64 :: IO (Ptr ())
  roundTrip (castPtr buf) True
  roundTrip (castPtr buf) 'x'
  roundTrip (castPtr buf) '\x10FFFF'
  roundTrip (castPtr buf) (-1234567890123 :: Int)
  roundTrip (castPtr buf) (1234567890123 :: Word)
  roundTrip (castPtr buf) (3.25 :: Float)
  roundTrip (castPtr buf) (-1.0e300 :: Double)
  roundTrip (castPtr buf) (-128 :: Int8)
  roundTrip (castPtr buf) (-32768 :: Int16)
  roundTrip (castPtr buf) (-2147483648 :: Int32)
  roundTrip (castPtr buf) (minBound :: Int64)
  roundTrip (castPtr buf) (255 :: Word8)
  roundTrip (castPtr buf) (65535 :: Word16)
  roundTrip (castPtr buf) (4294967295 :: Word32)
  roundTrip (castPtr buf) (maxBound :: Word64)
  roundTrip (castPtr buf) (nullPtr `plusPtr` 4096 :: Ptr Int)
  roundTrip (castPtr buf) (castPtrToFunPtr (nullPtr `plusPtr` 8192) :: FunPtr (IO ()))
  roundTrip (castPtr buf) (ptrToIntPtr (nullPtr `plusPtr` (-1)))
  roundTrip (castPtr buf) (ptrToWordPtr (nullPtr `plusPtr` (-1)))
  -- the bytes, little-endian, and one type read through another's
  poke (castPtr buf) (0x0102030405060708 :: Word64)
  bytes buf 8 >>= print
  (peek (castPtr buf) :: IO Word32) >>= print
  (peekByteOff buf 4 :: IO Int16) >>= print
  poke (castPtr buf) (-2 :: Int32)
  (peek (castPtr buf) :: IO Word32) >>= print
  (peek (castPtr buf) :: IO Word8) >>= print
  (peek (castPtr buf) :: IO Bool) >>= print
  poke (castPtr buf) False
  (peek (castPtr buf) :: IO Int32) >>= print
  poke (castPtr buf) (1.5 :: Float)
  (peek (castPtr buf) :: IO Word32) >>= print
  poke (castPtr buf) 'A'
  (peek (castPtr buf) :: IO Int32) >>= print
  -- the ruling: Int and Word poked then peeked, their 64 bits, and C's 64 bits past 2^62 read modulo 2^63
  mapM_ (\n -> poke (castPtr buf) n >> (peek (castPtr buf) :: IO Int) >>= \m -> print (m == n))
        [minBound, -1, 0, maxBound :: Int]
  mapM_ (\n -> poke (castPtr buf) n >> (peek (castPtr buf) :: IO Word) >>= \m -> print (m == n))
        [0, maxBound :: Word]
  poke (castPtr buf) (minBound :: Int) >> (peek (castPtr buf) :: IO Word64) >>= print
  poke (castPtr buf) (maxBound :: Word) >> (peek (castPtr buf) :: IO Word64) >>= print
  pokeByteOff buf 8 (4611686018427387911 :: Word64)
  _ <- memcpy buf (buf `plusPtr` 8) 8
  (peek (castPtr buf) :: IO Int) >>= print
  (peek (castPtr buf) :: IO Word) >>= print
  pokeByteOff buf 8 (18446744073709551614 :: Word64)
  _ <- memcpy buf (buf `plusPtr` 8) 8
  (peek (castPtr buf) :: IO Int) >>= print
  (peek (castPtr buf) :: IO Word) >>= print
  free buf
