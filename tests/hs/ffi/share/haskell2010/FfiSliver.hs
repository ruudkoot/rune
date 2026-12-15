-- A test's sliver of the 2010 Report's Foreign.* (chapters 24 to 37) for the
-- FFI's tests (tests/hs/ffi; the haskell2010 roadmap's M15 and M16): what
-- the library has not yet, C strings, until M16c writes Foreign.C.String.
-- Foreign.Ptr, Foreign.Storable and Foreign.Marshal.Alloc (M16a) and four
-- of Foreign.C.Types's C types (M16b) are the library's, re-exported, with
-- short names for a CInt's peek and poke that E10's programs use.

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
import Foreign.C.Types (CInt(..), CChar(..), CSize(..), CDouble(..))
import qualified System.IO.Error (catch)

-- ---- Core's primitives (CorePrimFfi) ----

ffi_live       :: IO Int
ffi_peek_bytes :: Word64 -> Int -> IO Str
ffi_poke_bytes :: Word64 -> Str -> IO ()

-- the number of the process's live identities of Rune's foreign layer
liveResources :: IO Int
liveResources = ffi_live

type CString = Ptr CChar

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
