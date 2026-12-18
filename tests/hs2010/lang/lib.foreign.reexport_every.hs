-- rows: ffi.marshal.modules
-- Report 2010 24 and 8.6: Foreign combines the interfaces of Data.Bits, Data.Int, Data.Word, Foreign.Ptr,
-- Foreign.ForeignPtr, Foreign.StablePtr, Foreign.Storable and Foreign.Marshal (with Foreign.Marshal.Alloc, Array, Error
-- and Utils), a name of each used here through Foreign alone, and no more of them: this module's own CInt, Foreign.C's
-- name, and unsafePerformIO, base's old export, are used unqualified, ambiguous with nothing Foreign exports. Foreign
-- and Foreign.C are both available, as 8.6 says, chapter 8's strlen imported over Foreign.C's types.
module Main (main) where

import Foreign
import qualified Foreign.C as C

foreign import ccall unsafe "string.h strlen" c_strlen :: C.CString -> IO C.CSize

-- names Foreign does not export, this module's own
newtype CInt = CInt Int32 deriving Show

unsafePerformIO :: IO a -> a
unsafePerformIO = unsafeLocalState

main :: IO ()
main = do
  -- Data.Bits, Data.Int and Data.Word
  print (shiftL (1 :: Int8) 6, complement (0 :: Word16), testBit (5 :: Word32) 2, bitSize (0 :: Int64),
         xor (6 :: Word8) 3)
  -- Foreign.Storable, Foreign.Ptr and Foreign.Marshal.Alloc
  p <- malloc :: IO (Ptr Int32)
  poke p 42
  v <- peek p
  print (v, sizeOf v, alignment v, nullPtr `plusPtr` 8 `minusPtr` (nullPtr :: Ptr ()),
         castPtr p == (castPtr p :: Ptr Word8))
  free p
  -- Foreign.Marshal.Array and Foreign.Marshal.Utils
  xs <- withArrayLen [1, 2, 3 :: Word16]
          (\n q -> peekArray n q >>= \ys -> peek (advancePtr q 2) >>= \z -> return (n, ys, z))
  print xs
  b <- with (7 :: Int64) peek
  print (b, fromBool True :: Int32, toBool (0 :: Word8))
  q <- new (9 :: Int16)
  maybePeek peek q >>= print
  free q
  -- Foreign.Marshal.Error
  r <- throwIfNeg (\n -> "negative " ++ show n) (return (3 :: Int))
  void (return r)
  print r
  -- Foreign.Marshal's own
  print (unsafePerformIO (with (11 :: Int32) peek), CInt 12)
  -- Foreign.ForeignPtr
  fp <- mallocForeignPtr :: IO (ForeignPtr Word32)
  withForeignPtr fp (\x -> poke x 13)
  withForeignPtr fp peek >>= print
  -- Foreign.StablePtr
  sp <- newStablePtr "kept"
  deRefStablePtr sp >>= putStrLn
  freeStablePtr sp
  -- Foreign.C, beside Foreign
  n <- C.withCString "foreign" c_strlen
  print n
