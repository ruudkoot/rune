-- Module Data.Int, chapter 18 of the Haskell 2010 Report, which prints no
-- code for it: rhc's, over Core's Int and its int primitives and Core's
-- Word64 (the haskell2010 roadmap's D21 and D22, M14), base 4.3 the reading
-- where the chapter says nothing (Enum's errors; Read through Integer), as
-- provenance.tsv says. A modified version of the Report and of base, which
-- does not define Haskell 2010: LICENSE says what was changed.
--
-- All arithmetic is modulo 2^n, n the type's bits (18): Int's 63 (D21),
-- Int8 to Int32 an Int narrowed after each operation, Int64 the 64 bits of
-- a Word64 (D22); minBound `quot` (-1) is minBound (D21). Their Storable
-- instances are Foreign's.

module Data.Int ( Int, Int8, Int16, Int32, Int64 ) where

import Data.Bits
import Data.Ix (Ix(range, index, inRange))
import PreludeRuntime2010 (int_andb, int_orb, int_xorb, int_notb,
                           int_lsl, int_lsr, int_asr,      -- Core's (M11)
                           Word64, word_from_int,          -- Core's (D22)
                           word64_add, word64_sub, word64_mul, word64_neg,
                           word64_andb, word64_orb, word64_xorb, word64_notb,
                           word64_lsl, word64_lsr, word64_asr,
                           word64_eq, word64_ne,
                           word64_from_int, word64_to_int, word64_to_int_x,
                           int64_lt, int64_le, int64_gt, int64_ge,
                           int64_quot, int64_rem, int64_div, int64_mod,
                           bits64, minus64, low32, count64, rotate64)

-- Enum's errors, base 4.3's texts (GHC/Word.hs:51-74)
succError, predError :: String -> a
succError t      =  error ("Enum.succ{" ++ t ++ "}: tried to take `succ' of maxBound")
predError t      =  error ("Enum.pred{" ++ t ++ "}: tried to take `pred' of minBound")

toEnumError :: Show a => String -> Int -> (a, a) -> b
toEnumError t i bounds =
    error ("Enum.toEnum{" ++ t ++ "}: tag (" ++ show i ++ ") is outside of bounds " ++ show bounds)

fromEnumError :: Show a => String -> a -> b
fromEnumError t x =
    error ("Enum.fromEnum{" ++ t ++ "}: value (" ++ show x ++ ") is outside of Int's bounds "
           ++ show (minBound :: Int, maxBound :: Int))

-- Int8: an Int holding a value of 8 bits, sign-extended, narrowed after
-- each operation (D22), so that its arithmetic is modulo 2^8 (18)
newtype Int8 = I8 Int

-- the Int8 of an Int's low 8 bits, read in two's complement
narrowI8 :: Int -> Int8
narrowI8 x = I8 (int_asr (int_lsl x 55) 55)

instance Eq Int8 where
    I8 x == I8 y           =  x == y
    I8 x /= I8 y           =  x /= y

instance Ord Int8 where
    compare (I8 x) (I8 y)  =  compare x y
    I8 x <  I8 y           =  x <  y
    I8 x <= I8 y           =  x <= y
    I8 x >  I8 y           =  x >  y
    I8 x >= I8 y           =  x >= y

instance Show Int8 where
    showsPrec p (I8 x)     =  showsPrec p x

instance Read Int8 where
    readsPrec p s          =  [(fromInteger x, r) | (x, r) <- readsPrec p s]

instance Num Int8 where
    I8 x + I8 y            =  narrowI8 (x + y)
    I8 x - I8 y            =  narrowI8 (x - y)
    I8 x * I8 y            =  narrowI8 (x * y)
    negate (I8 x)          =  narrowI8 (negate x)
    abs (I8 x)             =  narrowI8 (abs x)
    signum (I8 x)          =  I8 (signum x)
    fromInteger n          =  narrowI8 (fromInteger n)

instance Bounded Int8 where
    minBound               =  I8 (-128)
    maxBound               =  I8 127

instance Real Int8 where
    toRational (I8 x)      =  toRational x

instance Enum Int8 where
    succ x
      | x == maxBound      =  succError "Int8"
      | otherwise          =  x + 1
    pred x
      | x == minBound      =  predError "Int8"
      | otherwise          =  x - 1
    toEnum n
      | n >= -128 && n <= 127 = I8 n
      | otherwise          =  toEnumError "Int8" n (minBound :: Int8, maxBound :: Int8)
    fromEnum (I8 x)        =  x
    enumFrom x             =  enumFromTo x maxBound
    enumFromThen x y       =  enumFromThenTo x y (if y >= x then maxBound else minBound)

-- minBound `quot` (-1) and `div` (-1) are minBound, modulo 2^8 (D21);
-- a remainder is never past the bounds
instance Integral Int8 where
    quot (I8 x) (I8 y)     =  narrowI8 (quot x y)
    rem (I8 x) (I8 y)      =  I8 (rem x y)
    div (I8 x) (I8 y)      =  narrowI8 (div x y)
    mod (I8 x) (I8 y)      =  I8 (mod x y)
    quotRem (I8 x) (I8 y)  =  (narrowI8 (quot x y), I8 (rem x y))
    divMod (I8 x) (I8 y)   =  (narrowI8 (div x y), I8 (mod x y))
    toInteger (I8 x)       =  toInteger x

instance Ix Int8 where
    range (m, n)           =  [m .. n]
    index b@(I8 m, _) i@(I8 k)
      | inRange b i        =  k - m
      | otherwise          =  error "Ix.index: Index out of range."
    inRange (m, n) i       =  m <= i && i <= n

-- a shift's count of 8 or more gives 0, or 0 or -1 by the sign (18)
instance Bits Int8 where
    I8 x .&. I8 y          =  I8 (int_andb x y)
    I8 x .|. I8 y          =  I8 (int_orb x y)
    I8 x `xor` I8 y        =  I8 (int_xorb x y)
    complement (I8 x)      =  I8 (int_notb x)
    I8 x `shift` i
      | i >= 0             =  narrowI8 (int_lsl x i)
      | otherwise          =  I8 (int_asr x (negate i))
    I8 x `shiftL` i        =  narrowI8 (int_lsl x i)
    I8 x `shiftR` i        =  I8 (int_asr x i)
    I8 x `rotate` i        =  case i `mod` 8 of
                                0 -> I8 x
                                k -> narrowI8 (int_orb (int_lsl u k) (int_lsr u (8 - k)))
      where u              =  int_andb x 255
    bitSize _              =  8
    isSigned _             =  True

-- Int16: an Int holding a value of 16 bits, sign-extended, narrowed after
-- each operation (D22), so that its arithmetic is modulo 2^16 (18)
newtype Int16 = I16 Int

-- the Int16 of an Int's low 16 bits, read in two's complement
narrowI16 :: Int -> Int16
narrowI16 x = I16 (int_asr (int_lsl x 47) 47)

instance Eq Int16 where
    I16 x == I16 y         =  x == y
    I16 x /= I16 y         =  x /= y

instance Ord Int16 where
    compare (I16 x) (I16 y) =  compare x y
    I16 x <  I16 y         =  x <  y
    I16 x <= I16 y         =  x <= y
    I16 x >  I16 y         =  x >  y
    I16 x >= I16 y         =  x >= y

instance Show Int16 where
    showsPrec p (I16 x)    =  showsPrec p x

instance Read Int16 where
    readsPrec p s          =  [(fromInteger x, r) | (x, r) <- readsPrec p s]

instance Num Int16 where
    I16 x + I16 y          =  narrowI16 (x + y)
    I16 x - I16 y          =  narrowI16 (x - y)
    I16 x * I16 y          =  narrowI16 (x * y)
    negate (I16 x)         =  narrowI16 (negate x)
    abs (I16 x)            =  narrowI16 (abs x)
    signum (I16 x)         =  I16 (signum x)
    fromInteger n          =  narrowI16 (fromInteger n)

instance Bounded Int16 where
    minBound               =  I16 (-32768)
    maxBound               =  I16 32767

instance Real Int16 where
    toRational (I16 x)     =  toRational x

instance Enum Int16 where
    succ x
      | x == maxBound      =  succError "Int16"
      | otherwise          =  x + 1
    pred x
      | x == minBound      =  predError "Int16"
      | otherwise          =  x - 1
    toEnum n
      | n >= -32768 && n <= 32767 = I16 n
      | otherwise          =  toEnumError "Int16" n (minBound :: Int16, maxBound :: Int16)
    fromEnum (I16 x)       =  x
    enumFrom x             =  enumFromTo x maxBound
    enumFromThen x y       =  enumFromThenTo x y (if y >= x then maxBound else minBound)

-- minBound `quot` (-1) and `div` (-1) are minBound, modulo 2^16 (D21);
-- a remainder is never past the bounds
instance Integral Int16 where
    quot (I16 x) (I16 y)   =  narrowI16 (quot x y)
    rem (I16 x) (I16 y)    =  I16 (rem x y)
    div (I16 x) (I16 y)    =  narrowI16 (div x y)
    mod (I16 x) (I16 y)    =  I16 (mod x y)
    quotRem (I16 x) (I16 y) =  (narrowI16 (quot x y), I16 (rem x y))
    divMod (I16 x) (I16 y) =  (narrowI16 (div x y), I16 (mod x y))
    toInteger (I16 x)      =  toInteger x

instance Ix Int16 where
    range (m, n)           =  [m .. n]
    index b@(I16 m, _) i@(I16 k)
      | inRange b i        =  k - m
      | otherwise          =  error "Ix.index: Index out of range."
    inRange (m, n) i       =  m <= i && i <= n

-- a shift's count of 16 or more gives 0, or 0 or -1 by the sign (18)
instance Bits Int16 where
    I16 x .&. I16 y        =  I16 (int_andb x y)
    I16 x .|. I16 y        =  I16 (int_orb x y)
    I16 x `xor` I16 y      =  I16 (int_xorb x y)
    complement (I16 x)     =  I16 (int_notb x)
    I16 x `shift` i
      | i >= 0             =  narrowI16 (int_lsl x i)
      | otherwise          =  I16 (int_asr x (negate i))
    I16 x `shiftL` i       =  narrowI16 (int_lsl x i)
    I16 x `shiftR` i       =  I16 (int_asr x i)
    I16 x `rotate` i       =  case i `mod` 16 of
                                0 -> I16 x
                                k -> narrowI16 (int_orb (int_lsl u k) (int_lsr u (16 - k)))
      where u              =  int_andb x 65535
    bitSize _              =  16
    isSigned _             =  True

-- Int32: an Int holding a value of 32 bits, sign-extended, narrowed after
-- each operation (D22), so that its arithmetic is modulo 2^32 (18)
newtype Int32 = I32 Int

-- the Int32 of an Int's low 32 bits, read in two's complement
narrowI32 :: Int -> Int32
narrowI32 x = I32 (int_asr (int_lsl x 31) 31)

instance Eq Int32 where
    I32 x == I32 y         =  x == y
    I32 x /= I32 y         =  x /= y

instance Ord Int32 where
    compare (I32 x) (I32 y) =  compare x y
    I32 x <  I32 y         =  x <  y
    I32 x <= I32 y         =  x <= y
    I32 x >  I32 y         =  x >  y
    I32 x >= I32 y         =  x >= y

instance Show Int32 where
    showsPrec p (I32 x)    =  showsPrec p x

instance Read Int32 where
    readsPrec p s          =  [(fromInteger x, r) | (x, r) <- readsPrec p s]

instance Num Int32 where
    I32 x + I32 y          =  narrowI32 (x + y)
    I32 x - I32 y          =  narrowI32 (x - y)
    I32 x * I32 y          =  narrowI32 (x * y)
    negate (I32 x)         =  narrowI32 (negate x)
    abs (I32 x)            =  narrowI32 (abs x)
    signum (I32 x)         =  I32 (signum x)
    fromInteger n          =  narrowI32 (fromInteger n)

instance Bounded Int32 where
    minBound               =  I32 (-2147483648)
    maxBound               =  I32 2147483647

instance Real Int32 where
    toRational (I32 x)     =  toRational x

instance Enum Int32 where
    succ x
      | x == maxBound      =  succError "Int32"
      | otherwise          =  x + 1
    pred x
      | x == minBound      =  predError "Int32"
      | otherwise          =  x - 1
    toEnum n
      | n >= -2147483648 && n <= 2147483647 = I32 n
      | otherwise          =  toEnumError "Int32" n (minBound :: Int32, maxBound :: Int32)
    fromEnum (I32 x)       =  x
    enumFrom x             =  enumFromTo x maxBound
    enumFromThen x y       =  enumFromThenTo x y (if y >= x then maxBound else minBound)

-- minBound `quot` (-1) and `div` (-1) are minBound, modulo 2^32 (D21);
-- a remainder is never past the bounds
instance Integral Int32 where
    quot (I32 x) (I32 y)   =  narrowI32 (quot x y)
    rem (I32 x) (I32 y)    =  I32 (rem x y)
    div (I32 x) (I32 y)    =  narrowI32 (div x y)
    mod (I32 x) (I32 y)    =  I32 (mod x y)
    quotRem (I32 x) (I32 y) =  (narrowI32 (quot x y), I32 (rem x y))
    divMod (I32 x) (I32 y) =  (narrowI32 (div x y), I32 (mod x y))
    toInteger (I32 x)      =  toInteger x

instance Ix Int32 where
    range (m, n)           =  [m .. n]
    index b@(I32 m, _) i@(I32 k)
      | inRange b i        =  k - m
      | otherwise          =  error "Ix.index: Index out of range."
    inRange (m, n) i       =  m <= i && i <= n

-- a shift's count of 32 or more gives 0, or 0 or -1 by the sign (18)
instance Bits Int32 where
    I32 x .&. I32 y        =  I32 (int_andb x y)
    I32 x .|. I32 y        =  I32 (int_orb x y)
    I32 x `xor` I32 y      =  I32 (int_xorb x y)
    complement (I32 x)     =  I32 (int_notb x)
    I32 x `shift` i
      | i >= 0             =  narrowI32 (int_lsl x i)
      | otherwise          =  I32 (int_asr x (negate i))
    I32 x `shiftL` i       =  narrowI32 (int_lsl x i)
    I32 x `shiftR` i       =  I32 (int_asr x i)
    I32 x `rotate` i       =  case i `mod` 32 of
                                0 -> I32 x
                                k -> narrowI32 (int_orb (int_lsl u k) (int_lsr u (32 - k)))
      where u              =  int_andb x 4294967295
    bitSize _              =  32
    isSigned _             =  True

-- Int64: the 64 bits of a Word64, read in two's complement; its arithmetic
-- Word64's, modulo 2^64, its comparisons and divisions int64's (D22)
newtype Int64 = I64 Word64

instance Eq Int64 where
    I64 x == I64 y         =  word64_eq x y
    I64 x /= I64 y         =  word64_ne x y

instance Ord Int64 where
    compare (I64 x) (I64 y)
      | int64_lt x y       =  LT
      | word64_eq x y      =  EQ
      | otherwise          =  GT
    I64 x <  I64 y         =  int64_lt x y
    I64 x <= I64 y         =  int64_le x y
    I64 x >  I64 y         =  int64_gt x y
    I64 x >= I64 y         =  int64_ge x y

instance Show Int64 where
    showsPrec p x          =  showsPrec p (toInteger x)

instance Read Int64 where
    readsPrec p s          =  [(fromInteger x, r) | (x, r) <- readsPrec p s]

instance Num Int64 where
    I64 x + I64 y          =  I64 (word64_add x y)
    I64 x - I64 y          =  I64 (word64_sub x y)
    I64 x * I64 y          =  I64 (word64_mul x y)
    negate (I64 x)         =  I64 (word64_neg x)
    abs x
      | x < 0              =  negate x
      | otherwise          =  x
    signum x
      | x > 0              =  1
      | x < 0              =  -1
      | otherwise          =  0
    fromInteger n          =  I64 (bits64 n)

instance Bounded Int64 where
    minBound               =  I64 (word64_lsl (word64_from_int 1) (word_from_int 63))
    maxBound               =  I64 (word64_lsr (word64_from_int (-1)) (word_from_int 1))

instance Real Int64 where
    toRational x           =  toRational (toInteger x)

instance Enum Int64 where
    succ x
      | x == maxBound      =  succError "Int64"
      | otherwise          =  x + 1
    pred x
      | x == minBound      =  predError "Int64"
      | otherwise          =  x - 1
    toEnum n               =  I64 (word64_from_int n)
    fromEnum x@(I64 w)
      | x >= toEnum minBound && x <= toEnum maxBound = word64_to_int_x w
      | otherwise          =  fromEnumError "Int64" x
    enumFrom x             =  enumFromTo x maxBound
    enumFromThen x y       =  enumFromThenTo x y (if y >= x then maxBound else minBound)
    enumFromTo x y         =  if x > y then [] else up x
                              where up i = i : (if i == y then [] else up (i + 1))
    enumFromThenTo x y z   =  map fromInteger (enumFromThenTo (toInteger x) (toInteger y) (toInteger z))

-- by -1, negation and 0, so that minBound `quot` (-1) is minBound (D21),
-- where int64's raise Overflow; by 0, int64's Div
instance Integral Int64 where
    quot (I64 x) (I64 y)
      | word64_eq y minus64 =  I64 (word64_neg x)
      | otherwise          =  I64 (int64_quot x y)
    rem (I64 x) (I64 y)
      | word64_eq y minus64 =  0
      | otherwise          =  I64 (int64_rem x y)
    div (I64 x) (I64 y)
      | word64_eq y minus64 =  I64 (word64_neg x)
      | otherwise          =  I64 (int64_div x y)
    mod (I64 x) (I64 y)
      | word64_eq y minus64 =  0
      | otherwise          =  I64 (int64_mod x y)
    quotRem x y            =  (quot x y, rem x y)
    divMod x y             =  (div x y, mod x y)
    toInteger (I64 x)      =  toInteger (word64_to_int_x (word64_asr x (word_from_int 32))) * 4294967296
                              + toInteger (word64_to_int (word64_andb x low32))

instance Ix Int64 where
    range (m, n)           =  [m .. n]
    index b@(m, _) i
      | inRange b i        =  fromEnum (i - m)
      | otherwise          =  error "Ix.index: Index out of range."
    inRange (m, n) i       =  m <= i && i <= n

-- a shift's count of 64 or more gives 0, or 0 or -1 by the sign (18)
instance Bits Int64 where
    I64 x .&. I64 y        =  I64 (word64_andb x y)
    I64 x .|. I64 y        =  I64 (word64_orb x y)
    I64 x `xor` I64 y      =  I64 (word64_xorb x y)
    complement (I64 x)     =  I64 (word64_notb x)
    x `shift` i
      | i >= 0             =  shiftL x i
      | otherwise          =  shiftR x (negate i)
    I64 x `shiftL` i       =  I64 (word64_lsl x (count64 i))
    I64 x `shiftR` i       =  I64 (word64_asr x (word_from_int (if i >= 0 && i < 64 then i else 63)))
    I64 x `rotate` i       =  I64 (rotate64 x i)
    bitSize _              =  64
    isSigned _             =  True

