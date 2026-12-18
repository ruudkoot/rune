-- Module Foreign.Marshal.Alloc, chapter 31 of the Haskell 2010 Report,
-- which prints no code for it: base 4.3's malloc, realloc and their
-- wrappers over C's malloc, realloc and free (G19), and rhc's alloca over
-- Rune's own allocation (the haskell2010 roadmap's M16), as provenance.tsv
-- says. A modified version of the Report and of base, which does not
-- define Haskell 2010: LICENSE says what was changed.
--
-- An allocation that fails gives nullPtr, as 31 says, where base raises an
-- IOError. A size is passed C as a CSize, size_t on the target of the
-- profile --ffi-profile names (Foreign.C.Types, M16b), as base passes it.

module Foreign.Marshal.Alloc (
    alloca, allocaBytes, malloc, mallocBytes, realloc, reallocBytes,
    free, finalizerFree
  ) where

import PreludeBuiltin (primElided)    -- the reader's binding of a primitive (src/rhc/library.sml, I5 to I7)
import PreludeRuntime2010 (Ptr(Ptr))
import Data.Word (Word64)
import Foreign.Ptr (FunPtr, nullPtr)
import Foreign.Storable (Storable(sizeOf))
import Foreign.C.Types (CSize(..))
import System.IO.Error (catch)

-- ---- Core's primitives (CorePrimFfi): Rune's storage, by identity ----

ffi_alloc   :: Int -> IO Int
ffi_address :: Int -> IO Word64
ffi_release :: Int -> IO ()

-- ---- C's (G19) ----

foreign import ccall unsafe "stdlib.h malloc"  c_malloc  :: CSize -> IO (Ptr a)
foreign import ccall unsafe "stdlib.h realloc" c_realloc :: Ptr a -> CSize -> IO (Ptr b)
foreign import ccall unsafe "stdlib.h free"    free      :: Ptr a -> IO ()

-- C's free, by its address (FinalizerPtr a, Foreign.ForeignPtr's synonym)
foreign import ccall unsafe "stdlib.h &free"   finalizerFree :: FunPtr (Ptr a -> IO ())

-- ---- 31.1.1, local allocation ----

-- the storage, zeroed, Rune's, released when f returns or raises; f is
-- given nullPtr where it cannot be had
alloca :: Storable a => (Ptr a -> IO b) -> IO b
alloca = doAlloca undefined
  where
    doAlloca :: Storable a' => a' -> (Ptr a' -> IO b') -> IO b'
    doAlloca dummy = allocaBytes (sizeOf dummy)

allocaBytes :: Int -> (Ptr a -> IO b) -> IO b
allocaBytes n f =
  catch (ffi_alloc n) (\_ -> return 0) >>= \i ->
  if i == 0 then f nullPtr
  else ffi_address i >>= \a ->
       catch (f (Ptr a)) (\e -> ffi_release i >> ioError e) >>= \r ->
       ffi_release i >> return r

-- ---- 31.1.2, dynamic allocation ----

malloc :: Storable a => IO (Ptr a)
malloc = doMalloc undefined
  where
    doMalloc :: Storable b => b -> IO (Ptr b)
    doMalloc dummy = mallocBytes (sizeOf dummy)

mallocBytes :: Int -> IO (Ptr a)
mallocBytes size = c_malloc (fromIntegral size)

realloc :: Storable b => Ptr a -> IO (Ptr b)
realloc = doRealloc undefined
  where
    doRealloc :: Storable b' => b' -> Ptr a' -> IO (Ptr b')
    doRealloc dummy ptr = c_realloc ptr (fromIntegral (sizeOf dummy))

-- base's: a size of 0 frees, and gives nullPtr
reallocBytes :: Ptr a -> Int -> IO (Ptr a)
reallocBytes ptr 0    = free ptr >> return nullPtr
reallocBytes ptr size = c_realloc ptr (fromIntegral size)
