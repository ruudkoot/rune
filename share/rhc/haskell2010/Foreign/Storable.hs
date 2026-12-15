-- Module Foreign.Storable, chapter 37 of the Haskell 2010 Report, which
-- prints no code for it: base 4.3's class and default methods, and rhc's
-- instances over D29's peeks and pokes (the haskell2010 roadmap's M16), as
-- provenance.tsv says. A modified version of the Report and of base, which
-- does not define Haskell 2010: LICENSE says what was changed.
--
-- Each instance reads and writes at an address with the primitive of its
-- C type's code (CorePrimFfi's, D29's): sizes and alignments are base's
-- on the target, where they differ between Rune's targets ForeignProfile's,
-- the module of the profile --ffi-profile names (M16b): a pointer's size,
-- Ptr's, FunPtr's, IntPtr's and WordPtr's, and the alignment of a 64-bit
-- integer and of a double, 4 on 32-bit x86 Linux, 8 elsewhere. Bool is an
-- Int32's 4 bytes and Char a code point's 4, as base has them. An Int and
-- a Word are 8 bytes: a peek of 64 stored bits wraps modulo 2^63, as Int's
-- arithmetic does (D21), and a poke writes the 63-bit value sign-extended
-- to 64 bits (zero-extended for Word), so that poke then peek is the
-- identity.

module Foreign.Storable (
    Storable(sizeOf, alignment, peekElemOff, pokeElemOff,
             peekByteOff, pokeByteOff, peek, poke)
  ) where

import PreludeBuiltin (primElided)    -- the reader's binding of a primitive (src/rhc/library.sml, I5 to I7)
import PreludeRuntime (float_from_double, float_to_double)
import PreludeRuntime2010 (Ptr(Ptr), FunPtr(FunPtr), Word,
                           word_from_int, word_to_int_x,
                           word64_add, word64_andb, word64_lsr, word64_lsl, word64_asr,
                           word64_from_int, word64_to_int_x)
import Data.Int (Int8, Int16, Int32, Int64)
import Data.Word (Word8, Word16, Word32, Word64)
import Foreign.Ptr (IntPtr, WordPtr, castPtr, plusPtr)
import Foreign.StablePtr (StablePtr, castStablePtrToPtr, castPtrToStablePtr)
import ForeignProfile (pointerBytes, int64Alignment, doubleAlignment, CIntPtrRep, CUIntPtrRep)

-- ---- Core's primitives (CorePrimFfi, D29): a type code and an address ----

ffi_peek_int  :: Int -> Word64 -> IO Int
ffi_peek_word :: Int -> Word64 -> IO Word64
ffi_peek_real :: Int -> Word64 -> IO Double
ffi_poke_int  :: Int -> Word64 -> Int -> IO ()
ffi_poke_word :: Int -> Word64 -> Word64 -> IO ()
ffi_poke_real :: Int -> Word64 -> Double -> IO ()

-- the class, base's
class Storable a where
    sizeOf      :: a -> Int
    alignment   :: a -> Int
    peekElemOff :: Ptr a -> Int -> IO a
    pokeElemOff :: Ptr a -> Int -> a -> IO ()
    peekByteOff :: Ptr b -> Int -> IO a
    pokeByteOff :: Ptr b -> Int -> a -> IO ()
    peek        :: Ptr a -> IO a
    poke        :: Ptr a -> a -> IO ()

    -- base's circular defaults, peekElemOff's its branch for compilers
    -- other than GHC
    peekElemOff ptr off     =  peekByteOff ptr (off * sizeOfPtr ptr undefined)
    pokeElemOff ptr off val =  pokeByteOff ptr (off * sizeOf val) val
    peekByteOff ptr off     =  peek (ptr `plusPtr` off)
    pokeByteOff ptr off     =  poke (ptr `plusPtr` off)
    peek ptr                =  peekElemOff ptr 0
    poke ptr                =  pokeElemOff ptr 0

sizeOfPtr :: Storable a => Ptr a -> a -> Int
sizeOfPtr _ x = sizeOf x

-- the address of the element i of n bytes each from p
at :: Ptr a -> Int -> Int -> Word64
at (Ptr a) n i = word64_add a (word64_from_int (n * i))

-- a Word64's low 63 bits, read signed, and an Int's 63 bits sign-extended
-- to 64; Word's 63 bits zero-extended
low63 :: Word64 -> Int
low63 w = word64_to_int_x (word64_asr (word64_lsl w one) one)
  where one = word_from_int 1

wordOfWord :: Word -> Word64
wordOfWord x = word64_andb (word64_from_int (word_to_int_x x)) (word64_lsr (word64_from_int (-1)) (word_from_int 1))

instance Storable Bool where
    sizeOf _          =  4
    alignment _       =  4
    peekElemOff p i   =  ffi_peek_int 5 (at p 4 i) >>= \n -> return (n /= 0)
    pokeElemOff p i x =  ffi_poke_int 5 (at p 4 i) (if x then 1 else 0)

instance Storable Char where
    sizeOf _          =  4
    alignment _       =  4
    peekElemOff p i   =  ffi_peek_int 6 (at p 4 i) >>= \n -> return (toEnum n)
    pokeElemOff p i x =  ffi_poke_int 6 (at p 4 i) (fromEnum x)

instance Storable Int where
    sizeOf _          =  8
    alignment _       =  int64Alignment
    peekElemOff p i   =  ffi_peek_word 7 (at p 8 i) >>= \w -> return (low63 w)
    pokeElemOff p i x =  ffi_poke_word 7 (at p 8 i) (word64_from_int x)

instance Storable Word where
    sizeOf _          =  8
    alignment _       =  int64Alignment
    peekElemOff p i   =  ffi_peek_word 8 (at p 8 i) >>= \w -> return (word_from_int (low63 w))
    pokeElemOff p i x =  ffi_poke_word 8 (at p 8 i) (wordOfWord x)

instance Storable Float where
    sizeOf _          =  4
    alignment _       =  4
    peekElemOff p i   =  ffi_peek_real 9 (at p 4 i) >>= \d -> return (float_from_double d)
    pokeElemOff p i x =  ffi_poke_real 9 (at p 4 i) (float_to_double x)

instance Storable Double where
    sizeOf _          =  8
    alignment _       =  doubleAlignment
    peekElemOff p i   =  ffi_peek_real 10 (at p 8 i)
    pokeElemOff p i x =  ffi_poke_real 10 (at p 8 i) x

instance Storable Int8 where
    sizeOf _          =  1
    alignment _       =  1
    peekElemOff p i   =  ffi_peek_int 1 (at p 1 i) >>= \n -> return (toEnum n)
    pokeElemOff p i x =  ffi_poke_int 1 (at p 1 i) (fromEnum x)

instance Storable Int16 where
    sizeOf _          =  2
    alignment _       =  2
    peekElemOff p i   =  ffi_peek_int 3 (at p 2 i) >>= \n -> return (toEnum n)
    pokeElemOff p i x =  ffi_poke_int 3 (at p 2 i) (fromEnum x)

instance Storable Int32 where
    sizeOf _          =  4
    alignment _       =  4
    peekElemOff p i   =  ffi_peek_int 5 (at p 4 i) >>= \n -> return (toEnum n)
    pokeElemOff p i x =  ffi_poke_int 5 (at p 4 i) (fromEnum x)

-- Int64's 64 bits a Word64's (Data.Int)
instance Storable Int64 where
    sizeOf _          =  8
    alignment _       =  int64Alignment
    peekElemOff p i   =  ffi_peek_word 7 (at p 8 i) >>= \w -> return (fromIntegral w)
    pokeElemOff p i x =  ffi_poke_word 7 (at p 8 i) (fromIntegral x)

instance Storable Word8 where
    sizeOf _          =  1
    alignment _       =  1
    peekElemOff p i   =  ffi_peek_int 2 (at p 1 i) >>= \n -> return (toEnum n)
    pokeElemOff p i x =  ffi_poke_int 2 (at p 1 i) (fromEnum x)

instance Storable Word16 where
    sizeOf _          =  2
    alignment _       =  2
    peekElemOff p i   =  ffi_peek_int 4 (at p 2 i) >>= \n -> return (toEnum n)
    pokeElemOff p i x =  ffi_poke_int 4 (at p 2 i) (fromEnum x)

instance Storable Word32 where
    sizeOf _          =  4
    alignment _       =  4
    peekElemOff p i   =  ffi_peek_int 6 (at p 4 i) >>= \n -> return (toEnum n)
    pokeElemOff p i x =  ffi_poke_int 6 (at p 4 i) (fromEnum x)

instance Storable Word64 where
    sizeOf _          =  8
    alignment _       =  int64Alignment
    peekElemOff p i   =  ffi_peek_word 8 (at p 8 i)
    pokeElemOff p i x =  ffi_poke_word 8 (at p 8 i) x

-- a pointer's bytes, the profile's, read and written at the VM's C's
-- width for a pointer (11)
instance Storable (Ptr a) where
    sizeOf _          =  pointerBytes
    alignment _       =  pointerBytes
    peekElemOff p i   =  ffi_peek_word 11 (at p pointerBytes i) >>= \w -> return (Ptr w)
    pokeElemOff p i (Ptr w) = ffi_poke_word 11 (at p pointerBytes i) w

instance Storable (FunPtr a) where
    sizeOf _          =  pointerBytes
    alignment _       =  pointerBytes
    peekElemOff p i   =  ffi_peek_word 11 (at p pointerBytes i) >>= \w -> return (FunPtr w)
    pokeElemOff p i (FunPtr w) = ffi_poke_word 11 (at p pointerBytes i) w

-- a StablePtr's number, a pointer's bytes as an address is
-- (Foreign.StablePtr), the profile's
instance Storable (StablePtr a) where
    sizeOf _          =  pointerBytes
    alignment _       =  pointerBytes
    peekElemOff p i   =  ffi_peek_word 11 (at p pointerBytes i) >>= \w -> return (castPtrToStablePtr (Ptr w))
    pokeElemOff p i x =  case castStablePtrToPtr x of Ptr w -> ffi_poke_word 11 (at p pointerBytes i) w

-- IntPtr's and WordPtr's bytes, intptr_t's and uintptr_t's on the
-- profile's target, their representations' (ForeignProfile)
instance Storable IntPtr where
    sizeOf _          =  pointerBytes
    alignment _       =  pointerBytes
    peekElemOff p i   =  peekElemOff (castPtr p :: Ptr CIntPtrRep) i >>= \n -> return (fromIntegral n)
    pokeElemOff p i x =  pokeElemOff (castPtr p :: Ptr CIntPtrRep) i (fromIntegral x)

instance Storable WordPtr where
    sizeOf _          =  pointerBytes
    alignment _       =  pointerBytes
    peekElemOff p i   =  peekElemOff (castPtr p :: Ptr CUIntPtrRep) i >>= \w -> return (fromIntegral w)
    pokeElemOff p i x =  pokeElemOff (castPtr p :: Ptr CUIntPtrRep) i (fromIntegral x)
