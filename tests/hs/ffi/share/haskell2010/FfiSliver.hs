-- A test's sliver of the 2010 Report's Foreign.* (chapters 24 to 37) for the
-- FFI's tests (tests/hs/ffi; the haskell2010 roadmap's M15), as E10's
-- prototype had it: C's types as newtypes, their constructors exported
-- (D32's (i)), storage, a CInt's peek and poke, C strings, over the family
-- CorePrimFfi's identities, until M16 writes Foreign.* over D29's
-- addresses. Not the Report's: a Ptr is a resource's identity, and Storable
-- is a handful of monomorphic functions.

module FfiSliver (
    Int8, Int16, Int32, Int64, Word8, Word16, Word32, Word64,
    Ptr, FunPtr, nullPtr, castPtr, plusPtr, nullFunPtr, castFunPtr, ptrIdentity,
    CInt(..), CChar(..), CSize(..), CDouble(..), CString,
    mallocBytes, free, peekCInt, pokeCInt, peekElemOffCInt, pokeElemOffCInt,
    newCString, peekCString, freeHaskellFunPtr, samePtr, liveResources,
    unsafePerformIO, catchIO
  ) where

import PreludeBuiltin (primElided)    -- the reader's binding of a primitive (src/rhc/library.sml, I5 to I7)
import PreludeRuntime (Str, str_size, primPackString, unsafe_perform_io)
import PreludeRuntime2010 (Ptr(Ptr), FunPtr(FunPtr))
import Data.Int (Int8(I8), Int16, Int32(I32), Int64)
import Data.Word (Word8, Word16, Word32, Word64(W64))
import qualified System.IO.Error (catch)

-- ---- Core's primitives (CorePrimFfi, CorePrim) ----

ffi_alloc   :: Int -> IO Int
ffi_read    :: Int -> Int -> Int -> IO Str
ffi_write   :: Int -> Int -> Str -> IO ()
ffi_view    :: Int -> Int -> Int -> IO Int
ffi_same    :: Int -> Int -> IO Bool
ffi_live    :: IO Int
ffi_release :: Int -> IO ()
ffi_enc_int :: Int -> Int -> Str
str_byte    :: Str -> Int -> Int
str_extract :: Str -> Int -> Int -> Str

-- ---- Foreign.Ptr (31) ----

nullPtr :: Ptr a
nullPtr = Ptr 0

castPtr :: Ptr a -> Ptr b
castPtr (Ptr n) = Ptr n

-- a view of no bytes at an offset: an address to give C, of which Rune
-- reads no byte
plusPtr :: Ptr a -> Int -> Ptr b
plusPtr (Ptr n) k = Ptr (unsafe_perform_io (ffi_view n k 0))

nullFunPtr :: FunPtr a
nullFunPtr = FunPtr 0

castFunPtr :: FunPtr a -> FunPtr b
castFunPtr (FunPtr n) = FunPtr n

ptrIdentity :: Ptr a -> Int
ptrIdentity (Ptr n) = n

-- a Ptr's equality is its identity's: two identities of one address differ
instance Eq (Ptr a) where
  Ptr a == Ptr b = a == b
instance Show (Ptr a) where
  showsPrec _ (Ptr n) = showString "<ptr #" . shows n . showChar '>'

samePtr :: Ptr a -> Ptr b -> IO Bool
samePtr (Ptr a) (Ptr b) = ffi_same a b

liveResources :: IO Int
liveResources = ffi_live

freeHaskellFunPtr :: FunPtr a -> IO ()
freeHaskellFunPtr (FunPtr i) = ffi_release i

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

-- ---- Foreign.Marshal.Alloc (33), Foreign.Storable (37), Foreign.C.String (27) ----

mallocBytes :: Int -> IO (Ptr a)
mallocBytes n = ffi_alloc n >>= \i -> return (Ptr i)

free :: Ptr a -> IO ()
free (Ptr i) = ffi_release i

peekCInt :: Ptr CInt -> IO CInt
peekCInt p = peekElemOffCInt p 0

pokeCInt :: Ptr CInt -> CInt -> IO ()
pokeCInt p = pokeElemOffCInt p 0

peekElemOffCInt :: Ptr CInt -> Int -> IO CInt
peekElemOffCInt (Ptr i) k =
  ffi_read i (4 * k) 4 >>= \s ->
  let u = str_byte s 0 + 256 * (str_byte s 1 + 256 * (str_byte s 2 + 256 * str_byte s 3))
  in return (CInt (I32 (if u >= 2147483648 then u - 4294967296 else u)))

pokeElemOffCInt :: Ptr CInt -> Int -> CInt -> IO ()
pokeElemOffCInt (Ptr i) k (CInt (I32 n)) = ffi_write i (4 * k) (str_extract (ffi_enc_int 5 n) 1 4)

newCString :: String -> IO CString
newCString s =
  let b = primPackString s
  in ffi_alloc (str_size b + 1) >>= \i -> ffi_write i 0 b >> return (Ptr i)

peekCString :: CString -> IO String
peekCString (Ptr i) = go 0
  where go k = ffi_read i k 1 >>= \s ->
               let c = str_byte s 0
               in if c == 0 then return [] else go (k + 1) >>= \rest -> return (toEnum c : rest)

unsafePerformIO :: IO a -> a
unsafePerformIO = unsafe_perform_io

-- 98's catch, which 2010's Prelude leaves to System.IO.Error, in one place
-- for the tests whatever M14 names it there
catchIO :: IO a -> (IOError -> IO a) -> IO a
catchIO = System.IO.Error.catch
