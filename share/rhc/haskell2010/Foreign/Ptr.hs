-- Module Foreign.Ptr, chapter 35 of the Haskell 2010 Report, which prints
-- no code for it: rhc's, over D29's addresses (the haskell2010 roadmap's
-- M16), base 4.3 the reading where the chapter says nothing (Show's form,
-- alignPtr's arithmetic), as provenance.tsv says. A modified version of the
-- Report and of base, which does not define Haskell 2010: LICENSE says what
-- was changed.
--
-- A Ptr and a FunPtr are PreludeRuntime2010's newtypes of a Word64, a
-- native address, nullPtr 0; their arithmetic is modulo 2^64, and minusPtr
-- an Int modulo 2^63 as Int's arithmetic is (D21). IntPtr and WordPtr are
-- C99's intptr_t and uintptr_t on the target, newtypes of the types
-- ForeignProfile gives them, the profile --ffi-profile names (M16b): an
-- Int64 and a Word64 where a pointer is 64 bits, an Int32 and a Word32
-- where it is 32, each converted to and from a Ptr losslessly on its
-- target. Show writes a pointer's hexadecimal digits, two to each of its
-- bytes. Their Storable instances are Foreign.Storable's.

module Foreign.Ptr (
    Ptr, nullPtr, castPtr, plusPtr, alignPtr, minusPtr,
    FunPtr, nullFunPtr, castFunPtr, castFunPtrToPtr, castPtrToFunPtr,
    freeHaskellFunPtr,
    IntPtr, ptrToIntPtr, intPtrToPtr,
    WordPtr, ptrToWordPtr, wordPtrToPtr
  ) where

import PreludeBuiltin (primElided)    -- the reader's binding of a primitive (src/rhc/library.sml, I5 to I7)
import PreludeRuntime2010 (Ptr(Ptr), FunPtr(FunPtr),
                           word_from_int, word64_add, word64_sub, word64_mod,
                           word64_from_int, word64_to_int, word64_to_int_x,
                           word64_lsl, word64_asr)
import Data.Bits
import Data.Int (Int64)
import Data.Word (Word64)
import Numeric (showHex)
import ForeignProfile (pointerBytes, CIntPtrRep, CUIntPtrRep)

-- Core's primitive (CorePrimFfi): the callback of a wrapper's address
-- released
ffi_free_fun_ptr :: Word64 -> IO ()

-- the Int of a Word64's low 63 bits, read signed: the Word64 modulo 2^63
low63 :: Word64 -> Int
low63 w = word64_to_int_x (word64_asr (word64_lsl w one) one)
  where one = word_from_int 1

-- ---- 35.1, data pointers ----

nullPtr :: Ptr a
nullPtr = Ptr (word64_from_int 0)

castPtr :: Ptr a -> Ptr b
castPtr (Ptr a) = Ptr a

plusPtr :: Ptr a -> Int -> Ptr b
plusPtr (Ptr a) d = Ptr (word64_add a (word64_from_int d))

-- base's arithmetic: the address advanced to the next multiple of the
-- constraint's magnitude, itself where it is one
alignPtr :: Ptr a -> Int -> Ptr a
alignPtr p@(Ptr a) i =
  case word64_to_int (word64_mod a (word64_from_int (abs i))) of
    0 -> p
    n -> plusPtr p (i - n)

minusPtr :: Ptr a -> Ptr b -> Int
minusPtr (Ptr a) (Ptr b) = low63 (word64_sub a b)

instance Eq (Ptr a) where
    Ptr a == Ptr b         =  a == b
    Ptr a /= Ptr b         =  a /= b

instance Ord (Ptr a) where
    compare (Ptr a) (Ptr b) = compare a b
    Ptr a <  Ptr b         =  a <  b
    Ptr a <= Ptr b         =  a <= b
    Ptr a >  Ptr b         =  a >  b
    Ptr a >= Ptr b         =  a >= b

-- base's form: 0x and the address's hexadecimal digits, two to each byte
-- of a pointer, sixteen on a 64-bit target
instance Show (Ptr a) where
    showsPrec _ (Ptr a) rs = '0' : 'x' : replicate (2 * pointerBytes - length ds) '0' ++ ds ++ rs
      where ds = showHex a ""

-- ---- 35.2, function pointers ----

nullFunPtr :: FunPtr a
nullFunPtr = FunPtr (word64_from_int 0)

castFunPtr :: FunPtr a -> FunPtr b
castFunPtr (FunPtr a) = FunPtr a

castFunPtrToPtr :: FunPtr a -> Ptr b
castFunPtrToPtr (FunPtr a) = Ptr a

castPtrToFunPtr :: Ptr a -> FunPtr b
castPtrToFunPtr (Ptr a) = FunPtr a

-- a wrapper's callback released (CorePrimFfi's table of wrappers); nothing
-- for nullFunPtr, an IOError for an address no wrapper gave
freeHaskellFunPtr :: FunPtr a -> IO ()
freeHaskellFunPtr (FunPtr a) = ffi_free_fun_ptr a

instance Eq (FunPtr a) where
    FunPtr a == FunPtr b   =  a == b
    FunPtr a /= FunPtr b   =  a /= b

instance Ord (FunPtr a) where
    compare (FunPtr a) (FunPtr b) = compare a b
    FunPtr a <  FunPtr b   =  a <  b
    FunPtr a <= FunPtr b   =  a <= b
    FunPtr a >  FunPtr b   =  a >  b
    FunPtr a >= FunPtr b   =  a >= b

instance Show (FunPtr a) where
    showsPrec p = showsPrec p . castFunPtrToPtr

-- ---- 35.3, integral types of pointers ----

newtype IntPtr = IntPtr CIntPtrRep

newtype WordPtr = WordPtr CUIntPtrRep

-- an address's bits, the low ones where a pointer is 32 bits; and back,
-- an IntPtr's bits read unsigned, as C's cast of intptr_t to a pointer
ptrToIntPtr :: Ptr a -> IntPtr
ptrToIntPtr (Ptr a) = IntPtr (fromIntegral a)

intPtrToPtr :: IntPtr -> Ptr a
intPtrToPtr (IntPtr n) = Ptr (fromIntegral (fromIntegral n :: CUIntPtrRep))

ptrToWordPtr :: Ptr a -> WordPtr
ptrToWordPtr (Ptr a) = WordPtr (fromIntegral a)

wordPtrToPtr :: WordPtr -> Ptr a
wordPtrToPtr (WordPtr w) = Ptr (fromIntegral w)

-- IntPtr's instances, its representation's
instance Eq IntPtr where
    IntPtr x == IntPtr y   =  x == y
    IntPtr x /= IntPtr y   =  x /= y

instance Ord IntPtr where
    compare (IntPtr x) (IntPtr y) = compare x y
    IntPtr x <  IntPtr y   =  x <  y
    IntPtr x <= IntPtr y   =  x <= y
    IntPtr x >  IntPtr y   =  x >  y
    IntPtr x >= IntPtr y   =  x >= y

instance Show IntPtr where
    showsPrec p (IntPtr x) = showsPrec p x

instance Read IntPtr where
    readsPrec p s          =  [(IntPtr x, r) | (x, r) <- readsPrec p s]

instance Num IntPtr where
    IntPtr x + IntPtr y    =  IntPtr (x + y)
    IntPtr x - IntPtr y    =  IntPtr (x - y)
    IntPtr x * IntPtr y    =  IntPtr (x * y)
    negate (IntPtr x)      =  IntPtr (negate x)
    abs (IntPtr x)         =  IntPtr (abs x)
    signum (IntPtr x)      =  IntPtr (signum x)
    fromInteger n          =  IntPtr (fromInteger n)

instance Bounded IntPtr where
    minBound               =  IntPtr minBound
    maxBound               =  IntPtr maxBound

instance Real IntPtr where
    toRational (IntPtr x)  =  toRational x

instance Enum IntPtr where
    succ (IntPtr x)        =  IntPtr (succ x)
    pred (IntPtr x)        =  IntPtr (pred x)
    toEnum n               =  IntPtr (toEnum n)
    fromEnum (IntPtr x)    =  fromEnum x
    enumFrom (IntPtr x)    =  map IntPtr (enumFrom x)
    enumFromThen (IntPtr x) (IntPtr y) = map IntPtr (enumFromThen x y)
    enumFromTo (IntPtr x) (IntPtr y) = map IntPtr (enumFromTo x y)
    enumFromThenTo (IntPtr x) (IntPtr y) (IntPtr z) = map IntPtr (enumFromThenTo x y z)

instance Integral IntPtr where
    quot (IntPtr x) (IntPtr y) = IntPtr (quot x y)
    rem (IntPtr x) (IntPtr y)  = IntPtr (rem x y)
    div (IntPtr x) (IntPtr y)  = IntPtr (div x y)
    mod (IntPtr x) (IntPtr y)  = IntPtr (mod x y)
    quotRem (IntPtr x) (IntPtr y) = case quotRem x y of (q, r) -> (IntPtr q, IntPtr r)
    divMod (IntPtr x) (IntPtr y)  = case divMod x y of (q, r) -> (IntPtr q, IntPtr r)
    toInteger (IntPtr x)   =  toInteger x

instance Bits IntPtr where
    IntPtr x .&. IntPtr y  =  IntPtr (x .&. y)
    IntPtr x .|. IntPtr y  =  IntPtr (x .|. y)
    xor (IntPtr x) (IntPtr y) = IntPtr (xor x y)
    complement (IntPtr x)  =  IntPtr (complement x)
    shift (IntPtr x) i     =  IntPtr (shift x i)
    rotate (IntPtr x) i    =  IntPtr (rotate x i)
    bit i                  =  IntPtr (bit i)
    setBit (IntPtr x) i    =  IntPtr (setBit x i)
    clearBit (IntPtr x) i  =  IntPtr (clearBit x i)
    complementBit (IntPtr x) i = IntPtr (complementBit x i)
    testBit (IntPtr x) i   =  testBit x i
    bitSize (IntPtr x)     =  bitSize x
    isSigned (IntPtr x)    =  isSigned x
    shiftL (IntPtr x) i    =  IntPtr (shiftL x i)
    shiftR (IntPtr x) i    =  IntPtr (shiftR x i)
    rotateL (IntPtr x) i   =  IntPtr (rotateL x i)
    rotateR (IntPtr x) i   =  IntPtr (rotateR x i)

-- WordPtr's instances, its representation's
instance Eq WordPtr where
    WordPtr x == WordPtr y =  x == y
    WordPtr x /= WordPtr y =  x /= y

instance Ord WordPtr where
    compare (WordPtr x) (WordPtr y) = compare x y
    WordPtr x <  WordPtr y =  x <  y
    WordPtr x <= WordPtr y =  x <= y
    WordPtr x >  WordPtr y =  x >  y
    WordPtr x >= WordPtr y =  x >= y

instance Show WordPtr where
    showsPrec p (WordPtr x) = showsPrec p x

instance Read WordPtr where
    readsPrec p s          =  [(WordPtr x, r) | (x, r) <- readsPrec p s]

instance Num WordPtr where
    WordPtr x + WordPtr y  =  WordPtr (x + y)
    WordPtr x - WordPtr y  =  WordPtr (x - y)
    WordPtr x * WordPtr y  =  WordPtr (x * y)
    negate (WordPtr x)     =  WordPtr (negate x)
    abs (WordPtr x)        =  WordPtr (abs x)
    signum (WordPtr x)     =  WordPtr (signum x)
    fromInteger n          =  WordPtr (fromInteger n)

instance Bounded WordPtr where
    minBound               =  WordPtr minBound
    maxBound               =  WordPtr maxBound

instance Real WordPtr where
    toRational (WordPtr x) =  toRational x

instance Enum WordPtr where
    succ (WordPtr x)       =  WordPtr (succ x)
    pred (WordPtr x)       =  WordPtr (pred x)
    toEnum n               =  WordPtr (toEnum n)
    fromEnum (WordPtr x)   =  fromEnum x
    enumFrom (WordPtr x)   =  map WordPtr (enumFrom x)
    enumFromThen (WordPtr x) (WordPtr y) = map WordPtr (enumFromThen x y)
    enumFromTo (WordPtr x) (WordPtr y) = map WordPtr (enumFromTo x y)
    enumFromThenTo (WordPtr x) (WordPtr y) (WordPtr z) = map WordPtr (enumFromThenTo x y z)

instance Integral WordPtr where
    quot (WordPtr x) (WordPtr y) = WordPtr (quot x y)
    rem (WordPtr x) (WordPtr y)  = WordPtr (rem x y)
    div (WordPtr x) (WordPtr y)  = WordPtr (div x y)
    mod (WordPtr x) (WordPtr y)  = WordPtr (mod x y)
    quotRem (WordPtr x) (WordPtr y) = case quotRem x y of (q, r) -> (WordPtr q, WordPtr r)
    divMod (WordPtr x) (WordPtr y)  = case divMod x y of (q, r) -> (WordPtr q, WordPtr r)
    toInteger (WordPtr x)  =  toInteger x

instance Bits WordPtr where
    WordPtr x .&. WordPtr y = WordPtr (x .&. y)
    WordPtr x .|. WordPtr y = WordPtr (x .|. y)
    xor (WordPtr x) (WordPtr y) = WordPtr (xor x y)
    complement (WordPtr x) =  WordPtr (complement x)
    shift (WordPtr x) i    =  WordPtr (shift x i)
    rotate (WordPtr x) i   =  WordPtr (rotate x i)
    bit i                  =  WordPtr (bit i)
    setBit (WordPtr x) i   =  WordPtr (setBit x i)
    clearBit (WordPtr x) i =  WordPtr (clearBit x i)
    complementBit (WordPtr x) i = WordPtr (complementBit x i)
    testBit (WordPtr x) i  =  testBit x i
    bitSize (WordPtr x)    =  bitSize x
    isSigned (WordPtr x)   =  isSigned x
    shiftL (WordPtr x) i   =  WordPtr (shiftL x i)
    shiftR (WordPtr x) i   =  WordPtr (shiftR x i)
    rotateL (WordPtr x) i  =  WordPtr (rotateL x i)
    rotateR (WordPtr x) i  =  WordPtr (rotateR x i)
