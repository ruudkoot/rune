-- A test's sliver of the 2010 Report's Foreign.* (chapters 24 to 37) for the
-- FFI's tests (tests/hs/ffi; the haskell2010 roadmap's M15 and M16): what
-- the library has not yet, C's types as newtypes, their constructors
-- exported (D32's (i)), with Storable instances of their widths on x86-64,
-- and C strings, until M16b and M16c write Foreign.C.Types and
-- Foreign.C.String. Foreign.Ptr, Foreign.Storable and Foreign.Marshal.Alloc
-- are the library's (M16a), re-exported, with short names for a CInt's
-- peek and poke that E10's programs use.

module FfiSliver (
    module Foreign.Ptr, module Foreign.Storable, module Foreign.Marshal.Alloc,
    Int8, Int16, Int32, Int64, Word8, Word16, Word32, Word64,
    CInt(..), CChar(..), CSize(..), CDouble(..), CString,
    peekCInt, pokeCInt, peekElemOffCInt, pokeElemOffCInt,
    newCString, peekCString, liveResources,
    unsafePerformIO, catchIO
  ) where

import PreludeBuiltin (primElided)    -- the reader's binding of a primitive (src/rhc/library.sml, I5 to I7)
import PreludeRuntime (Str, str_size, primPackString, primUnpackString, unsafe_perform_io)
import PreludeRuntime2010 (Ptr(Ptr))
import Data.Int (Int8, Int16, Int32, Int64)
import Data.Word (Word8, Word16, Word32, Word64)
import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc
import qualified System.IO.Error (catch)

-- ---- Core's primitives (CorePrimFfi) ----

ffi_live       :: IO Int
ffi_peek_bytes :: Word64 -> Int -> IO Str
ffi_poke_bytes :: Word64 -> Str -> IO ()

-- the number of the process's live identities of Rune's foreign layer
liveResources :: IO Int
liveResources = ffi_live

-- ---- Foreign.C.Types (28), for x86-64 ----

newtype CInt    = CInt Int32
newtype CChar   = CChar Int8
newtype CSize   = CSize Word64
newtype CDouble = CDouble Double

type CString = Ptr CChar

instance Eq CInt where
  CInt a == CInt b = a == b
instance Ord CInt where
  compare (CInt a) (CInt b) = compare a b
instance Show CInt where
  showsPrec p (CInt n) = showsPrec p n
instance Num CInt where
  CInt a + CInt b = CInt (a + b)
  CInt a - CInt b = CInt (a - b)
  CInt a * CInt b = CInt (a * b)
  negate (CInt a) = CInt (negate a)
  abs (CInt a) = CInt (abs a)
  signum (CInt a) = CInt (signum a)
  fromInteger n = CInt (fromInteger n)
instance Storable CInt where
  sizeOf _ = 4
  alignment _ = 4
  peekElemOff p i = peekElemOff (castPtr p) i >>= \n -> return (CInt n)
  pokeElemOff p i (CInt n) = pokeElemOff (castPtr p) i n

instance Eq CChar where
  CChar a == CChar b = a == b
instance Show CChar where
  showsPrec p (CChar n) = showsPrec p n
instance Storable CChar where
  sizeOf _ = 1
  alignment _ = 1
  peekElemOff p i = peekElemOff (castPtr p) i >>= \n -> return (CChar n)
  pokeElemOff p i (CChar n) = pokeElemOff (castPtr p) i n

instance Eq CSize where
  CSize a == CSize b = a == b
instance Show CSize where
  showsPrec p (CSize n) = showsPrec p n
instance Num CSize where
  CSize a + CSize b = CSize (a + b)
  CSize a - CSize b = CSize (a - b)
  CSize a * CSize b = CSize (a * b)
  negate (CSize a) = CSize (negate a)
  abs (CSize a) = CSize (abs a)
  signum (CSize a) = CSize (signum a)
  fromInteger n = CSize (fromInteger n)

instance Eq CDouble where
  CDouble a == CDouble b = a == b
instance Show CDouble where
  showsPrec p (CDouble d) = showsPrec p d
instance Num CDouble where
  CDouble a + CDouble b = CDouble (a + b)
  CDouble a - CDouble b = CDouble (a - b)
  CDouble a * CDouble b = CDouble (a * b)
  negate (CDouble a) = CDouble (negate a)
  abs (CDouble a) = CDouble (abs a)
  signum (CDouble a) = CDouble (signum a)
  fromInteger n = CDouble (fromInteger n)

peekCInt :: Ptr CInt -> IO CInt
peekCInt = peek

pokeCInt :: Ptr CInt -> CInt -> IO ()
pokeCInt = poke

peekElemOffCInt :: Ptr CInt -> Int -> IO CInt
peekElemOffCInt = peekElemOff

pokeElemOffCInt :: Ptr CInt -> Int -> CInt -> IO ()
pokeElemOffCInt = pokeElemOff

-- ---- Foreign.C.String (27): UTF-8, C's malloc ----

newCString :: String -> IO CString
newCString s =
  let b = primPackString s
      n = str_size b
  in mallocBytes (n + 1) >>= \p@(Ptr a) ->
     ffi_poke_bytes a b >> pokeByteOff p n (0 :: Int8) >> return p

peekCString :: CString -> IO String
peekCString p@(Ptr a) = go 0
  where go k = peekByteOff p k >>= \c ->
               if (c :: Int8) == 0 then ffi_peek_bytes a k >>= \s -> return (primUnpackString s) else go (k + 1)

unsafePerformIO :: IO a -> a
unsafePerformIO = unsafe_perform_io

-- 98's catch, which 2010's Prelude leaves to System.IO.Error, in one place
-- for the tests
catchIO :: IO a -> (IOError -> IO a) -> IO a
catchIO = System.IO.Error.catch
