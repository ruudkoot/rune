{-# LANGUAGE GeneralizedNewtypeDeriving, DerivingStrategies #-}
-- Module Foreign.C.Types, chapter 28 of the Haskell 2010 Report, which
-- prints no code for it: base 4.3's newtypes of C's types, each over the
-- type of Data.Int or Data.Word of its C type's width and signedness on
-- the target, and each instance its representation's, derived by
-- GeneralizedNewtypeDeriving as base derives them (the haskell2010
-- roadmap's M16b), Show and Read too, which base writes by hand to the
-- same effect, as provenance.tsv says. A modified version of the Report
-- and of base, which does not define Haskell 2010: LICENSE says what was
-- changed.
--
-- The constructors are exported (D32's (i); reading N27 of
-- tests/hs2010/readings.md, of the contradictory text), where base 4.3
-- exports the types abstractly, so that a foreign import marshals a C type
-- as its representation (8.4.2), as the chapter's own examples do. Where
-- a C type's representation differs between Rune's targets, as long's,
-- size_t's and char's do, it is ForeignProfile's, the module of the
-- profile --ffi-profile names (share/rhc/ffi/LAYOUT; native, the host's,
-- by default). An .rbc holds the sizes of the profile it was compiled for
-- and names no target, so that it runs as C does only on a VM of that
-- profile's C (docs/rhc.md).

module Foreign.C.Types (
    -- 28.1.1, integral types
    CChar(..), CSChar(..), CUChar(..), CShort(..), CUShort(..), CInt(..), CUInt(..),
    CLong(..), CULong(..), CPtrdiff(..), CSize(..), CWchar(..), CSigAtomic(..),
    CLLong(..), CULLong(..), CIntPtr(..), CUIntPtr(..), CIntMax(..), CUIntMax(..),
    -- 28.1.2, numeric types
    CClock(..), CTime(..),
    -- 28.1.3, floating types
    CFloat(..), CDouble(..),
    -- 28.1.4, other types
    CFile, CFpos, CJmpBuf
  ) where

import Data.Bits (Bits)
import Data.Int (Int8, Int16, Int32, Int64)
import Data.Word (Word8, Word16, Word32, Word64)
import Foreign.Storable (Storable)
import ForeignProfile (CCharRep, CLongRep, CULongRep, CSizeRep, CPtrdiffRep, CIntPtrRep, CUIntPtrRep,
                       CWcharRep, CClockRep, CTimeRep)

-- ---- 28.1.1, integral types: Eq, Ord, Num, Enum, Storable, Real,
-- Bounded, Integral, Bits, Show and Read ----

newtype CChar = CChar CCharRep
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CSChar = CSChar Int8
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CUChar = CUChar Word8
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CShort = CShort Int16
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CUShort = CUShort Word16
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CInt = CInt Int32
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CUInt = CUInt Word32
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CLong = CLong CLongRep
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CULong = CULong CULongRep
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CPtrdiff = CPtrdiff CPtrdiffRep
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CSize = CSize CSizeRep
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CWchar = CWchar CWcharRep
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

-- sig_atomic_t, an int on every target of Rune's
newtype CSigAtomic = CSigAtomic Int32
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CLLong = CLLong Int64
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CULLong = CULLong Word64
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CIntPtr = CIntPtr CIntPtrRep
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CUIntPtr = CUIntPtr CUIntPtrRep
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

-- intmax_t and uintmax_t, a long long's 64 bits on every target of Rune's
newtype CIntMax = CIntMax Int64
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

newtype CUIntMax = CUIntMax Word64
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Bounded, Integral, Bits, Show, Read)

-- ---- 28.1.2, numeric types: Eq, Ord, Num, Enum, Storable, Real, Show
-- and Read ----

newtype CClock = CClock CClockRep
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Show, Read)

newtype CTime = CTime CTimeRep
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Show, Read)

-- ---- 28.1.3, floating types: Eq, Ord, Num, Enum, Storable, Real,
-- Fractional, Floating, RealFrac, RealFloat, Show and Read ----

newtype CFloat = CFloat Float
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Fractional, Floating, RealFrac, RealFloat, Show, Read)

newtype CDouble = CDouble Double
  deriving newtype (Eq, Ord, Num, Enum, Storable, Real, Fractional, Floating, RealFrac, RealFloat, Show, Read)

-- ---- 28.1.4, other types: C's FILE, fpos_t and jmp_buf, of no
-- instance, only a pointer's target (Ptr CFile) ----

data CFile = CFile

data CFpos = CFpos

data CJmpBuf = CJmpBuf
