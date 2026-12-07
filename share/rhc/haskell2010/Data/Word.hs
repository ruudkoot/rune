-- Module Data.Word, chapter 23 of the Haskell 2010 Report, which prints no
-- code for it: rhc's, over Core's Word and Word64 and its int primitives
-- (the haskell2010 roadmap's D21 and D22, M14), base 4.3 the reading where
-- the chapter says nothing (Enum's errors; Read through Integer), as
-- provenance.tsv says. A modified version of the Report and of base, which
-- does not define Haskell 2010: LICENSE says what was changed.
--
-- All arithmetic is modulo 2^n, n the type's bits (23): Word is the VM's
-- word, "the same size as Int", 63 bits (D22), Word8 to Word32 an Int
-- narrowed after each operation, Word64 the VM's Word64.word. Their
-- Storable instances are Foreign's.

module Data.Word ( Word, Word8, Word16, Word32, Word64 ) where

import Data.Bits
import Data.Ix (Ix(range, index, inRange))
import PreludeRuntime2010 (int_andb, int_orb, int_xorb, int_lsl, int_lsr,
                                                           -- Core's (M11)
                           Word, Word64,                   -- Core's (D22)
                           word_add, word_sub, word_mul, word_neg,
                           word_div, word_mod,
                           word_andb, word_orb, word_xorb, word_notb,
                           word_lsl, word_lsr,
                           word_eq, word_ne, word_lt, word_le, word_gt, word_ge,
                           word_from_int, word_to_int_x,
                           word64_add, word64_sub, word64_mul, word64_neg,
                           word64_div, word64_mod,
                           word64_andb, word64_orb, word64_xorb, word64_notb,
                           word64_lsl, word64_lsr,
                           word64_eq, word64_ne, word64_lt, word64_le,
                           word64_gt, word64_ge,
                           word64_from_int, word64_to_int,
                           bits64, low32, count64, rotate64)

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

-- Word: the VM's word, 63 bits, "the same size as Int" (23; D22)
instance Eq Word where
    (==)                   =  word_eq
    (/=)                   =  word_ne

instance Ord Word where
    compare x y
      | word_lt x y        =  LT
      | word_eq x y        =  EQ
      | otherwise          =  GT
    (<)                    =  word_lt
    (<=)                   =  word_le
    (>)                    =  word_gt
    (>=)                   =  word_ge

instance Show Word where
    showsPrec p x          =  showsPrec p (toInteger x)

instance Read Word where
    readsPrec p s          =  [(fromInteger x, r) | (x, r) <- readsPrec p s]

-- fromInteger: Int's, modulo 2^63, then its bits
instance Num Word where
    (+)                    =  word_add
    (-)                    =  word_sub
    (*)                    =  word_mul
    negate                 =  word_neg
    abs x                  =  x
    signum x
      | word_eq x 0        =  0
      | otherwise          =  1
    fromInteger n          =  word_from_int (fromInteger n)

instance Bounded Word where
    minBound               =  word_from_int 0
    maxBound               =  word_from_int (-1)

instance Real Word where
    toRational x           =  toRational (toInteger x)

instance Enum Word where
    succ x
      | x == maxBound      =  succError "Word"
      | otherwise          =  x + 1
    pred x
      | x == minBound      =  predError "Word"
      | otherwise          =  x - 1
    toEnum n
      | n >= 0             =  word_from_int n
      | otherwise          =  toEnumError "Word" n (minBound :: Word, maxBound :: Word)
    fromEnum x
      | word_le x (word_from_int maxBound) = word_to_int_x x
      | otherwise          =  fromEnumError "Word" x
    enumFrom x             =  enumFromTo x maxBound
    enumFromThen x y       =  enumFromThenTo x y (if y >= x then maxBound else minBound)
    enumFromTo x y         =  if x > y then [] else up x
                              where up i = i : (if i == y then [] else up (i + 1))
    enumFromThenTo x y z   =  map fromInteger (enumFromThenTo (toInteger x) (toInteger y) (toInteger z))

instance Integral Word where
    quot                   =  word_div
    rem                    =  word_mod
    div                    =  word_div
    mod                    =  word_mod
    quotRem x y            =  (word_div x y, word_mod x y)
    divMod x y             =  (word_div x y, word_mod x y)
    toInteger x
      | i >= 0             =  toInteger i
      | otherwise          =  toInteger i + 9223372036854775808
      where i              =  word_to_int_x x

instance Ix Word where
    range (m, n)           =  [m .. n]
    index b@(m, _) i
      | inRange b i        =  fromEnum (i - m)
      | otherwise          =  error "Ix.index: Index out of range."
    inRange (m, n) i       =  m <= i && i <= n

-- a shift's count of 63 or more gives 0 (23), guarded here, since the
-- VM's word_lsl and word_lsr do not say what they give there
instance Bits Word where
    (.&.)                  =  word_andb
    (.|.)                  =  word_orb
    xor                    =  word_xorb
    complement             =  word_notb
    x `shift` i
      | i >= 0             =  shiftL x i
      | otherwise          =  shiftR x (negate i)
    x `shiftL` i
      | i >= 0 && i < 63   =  word_lsl x (word_from_int i)
      | otherwise          =  0
    x `shiftR` i
      | i >= 0 && i < 63   =  word_lsr x (word_from_int i)
      | otherwise          =  0
    x `rotate` i           =  case i `mod` 63 of
                                0 -> x
                                k -> word_orb (word_lsl x (word_from_int k)) (word_lsr x (word_from_int (63 - k)))
    bitSize _              =  63
    isSigned _             =  False

-- Word8: an Int holding a value of 8 bits, from 0, narrowed after each
-- operation (D22), so that its arithmetic is modulo 2^8 (23)
newtype Word8 = W8 Int

-- the Word8 of an Int's low 8 bits
narrowW8 :: Int -> Word8
narrowW8 x = W8 (int_andb x 255)

instance Eq Word8 where
    W8 x == W8 y           =  x == y
    W8 x /= W8 y           =  x /= y

instance Ord Word8 where
    compare (W8 x) (W8 y)  =  compare x y
    W8 x <  W8 y           =  x <  y
    W8 x <= W8 y           =  x <= y
    W8 x >  W8 y           =  x >  y
    W8 x >= W8 y           =  x >= y

instance Show Word8 where
    showsPrec p (W8 x)     =  showsPrec p x

instance Read Word8 where
    readsPrec p s          =  [(fromInteger x, r) | (x, r) <- readsPrec p s]

instance Num Word8 where
    W8 x + W8 y            =  narrowW8 (x + y)
    W8 x - W8 y            =  narrowW8 (x - y)
    W8 x * W8 y            =  narrowW8 (x * y)
    negate (W8 x)          =  narrowW8 (negate x)
    abs x                  =  x
    signum (W8 x)          =  W8 (signum x)
    fromInteger n          =  narrowW8 (fromInteger n)

instance Bounded Word8 where
    minBound               =  W8 0
    maxBound               =  W8 255

instance Real Word8 where
    toRational (W8 x)      =  toRational x

instance Enum Word8 where
    succ x
      | x == maxBound      =  succError "Word8"
      | otherwise          =  x + 1
    pred x
      | x == minBound      =  predError "Word8"
      | otherwise          =  x - 1
    toEnum n
      | n >= 0 && n <= 255 = W8 n
      | otherwise          =  toEnumError "Word8" n (minBound :: Word8, maxBound :: Word8)
    fromEnum (W8 x)        =  x
    enumFrom x             =  enumFromTo x maxBound
    enumFromThen x y       =  enumFromThenTo x y (if y >= x then maxBound else minBound)

instance Integral Word8 where
    quot (W8 x) (W8 y)     =  W8 (quot x y)
    rem (W8 x) (W8 y)      =  W8 (rem x y)
    div (W8 x) (W8 y)      =  W8 (quot x y)
    mod (W8 x) (W8 y)      =  W8 (rem x y)
    quotRem (W8 x) (W8 y)  =  (W8 (quot x y), W8 (rem x y))
    divMod (W8 x) (W8 y)   =  (W8 (quot x y), W8 (rem x y))
    toInteger (W8 x)       =  toInteger x

instance Ix Word8 where
    range (m, n)           =  [m .. n]
    index b@(W8 m, _) i@(W8 k)
      | inRange b i        =  k - m
      | otherwise          =  error "Ix.index: Index out of range."
    inRange (m, n) i       =  m <= i && i <= n

-- a shift's count of 8 or more gives 0 (23)
instance Bits Word8 where
    W8 x .&. W8 y          =  W8 (int_andb x y)
    W8 x .|. W8 y          =  W8 (int_orb x y)
    W8 x `xor` W8 y        =  W8 (int_xorb x y)
    complement (W8 x)      =  W8 (int_xorb x 255)
    W8 x `shift` i
      | i >= 0             =  narrowW8 (int_lsl x i)
      | otherwise          =  W8 (int_lsr x (negate i))
    W8 x `shiftL` i        =  narrowW8 (int_lsl x i)
    W8 x `shiftR` i        =  W8 (int_lsr x i)
    W8 x `rotate` i        =  case i `mod` 8 of
                                0 -> W8 x
                                k -> narrowW8 (int_orb (int_lsl x k) (int_lsr x (8 - k)))
    bitSize _              =  8
    isSigned _             =  False

-- Word16: an Int holding a value of 16 bits, from 0, narrowed after each
-- operation (D22), so that its arithmetic is modulo 2^16 (23)
newtype Word16 = W16 Int

-- the Word16 of an Int's low 16 bits
narrowW16 :: Int -> Word16
narrowW16 x = W16 (int_andb x 65535)

instance Eq Word16 where
    W16 x == W16 y         =  x == y
    W16 x /= W16 y         =  x /= y

instance Ord Word16 where
    compare (W16 x) (W16 y) =  compare x y
    W16 x <  W16 y         =  x <  y
    W16 x <= W16 y         =  x <= y
    W16 x >  W16 y         =  x >  y
    W16 x >= W16 y         =  x >= y

instance Show Word16 where
    showsPrec p (W16 x)    =  showsPrec p x

instance Read Word16 where
    readsPrec p s          =  [(fromInteger x, r) | (x, r) <- readsPrec p s]

instance Num Word16 where
    W16 x + W16 y          =  narrowW16 (x + y)
    W16 x - W16 y          =  narrowW16 (x - y)
    W16 x * W16 y          =  narrowW16 (x * y)
    negate (W16 x)         =  narrowW16 (negate x)
    abs x                  =  x
    signum (W16 x)         =  W16 (signum x)
    fromInteger n          =  narrowW16 (fromInteger n)

instance Bounded Word16 where
    minBound               =  W16 0
    maxBound               =  W16 65535

instance Real Word16 where
    toRational (W16 x)     =  toRational x

instance Enum Word16 where
    succ x
      | x == maxBound      =  succError "Word16"
      | otherwise          =  x + 1
    pred x
      | x == minBound      =  predError "Word16"
      | otherwise          =  x - 1
    toEnum n
      | n >= 0 && n <= 65535 = W16 n
      | otherwise          =  toEnumError "Word16" n (minBound :: Word16, maxBound :: Word16)
    fromEnum (W16 x)       =  x
    enumFrom x             =  enumFromTo x maxBound
    enumFromThen x y       =  enumFromThenTo x y (if y >= x then maxBound else minBound)

instance Integral Word16 where
    quot (W16 x) (W16 y)   =  W16 (quot x y)
    rem (W16 x) (W16 y)    =  W16 (rem x y)
    div (W16 x) (W16 y)    =  W16 (quot x y)
    mod (W16 x) (W16 y)    =  W16 (rem x y)
    quotRem (W16 x) (W16 y) =  (W16 (quot x y), W16 (rem x y))
    divMod (W16 x) (W16 y) =  (W16 (quot x y), W16 (rem x y))
    toInteger (W16 x)      =  toInteger x

instance Ix Word16 where
    range (m, n)           =  [m .. n]
    index b@(W16 m, _) i@(W16 k)
      | inRange b i        =  k - m
      | otherwise          =  error "Ix.index: Index out of range."
    inRange (m, n) i       =  m <= i && i <= n

-- a shift's count of 16 or more gives 0 (23)
instance Bits Word16 where
    W16 x .&. W16 y        =  W16 (int_andb x y)
    W16 x .|. W16 y        =  W16 (int_orb x y)
    W16 x `xor` W16 y      =  W16 (int_xorb x y)
    complement (W16 x)     =  W16 (int_xorb x 65535)
    W16 x `shift` i
      | i >= 0             =  narrowW16 (int_lsl x i)
      | otherwise          =  W16 (int_lsr x (negate i))
    W16 x `shiftL` i       =  narrowW16 (int_lsl x i)
    W16 x `shiftR` i       =  W16 (int_lsr x i)
    W16 x `rotate` i       =  case i `mod` 16 of
                                0 -> W16 x
                                k -> narrowW16 (int_orb (int_lsl x k) (int_lsr x (16 - k)))
    bitSize _              =  16
    isSigned _             =  False

-- Word32: an Int holding a value of 32 bits, from 0, narrowed after each
-- operation (D22), so that its arithmetic is modulo 2^32 (23)
newtype Word32 = W32 Int

-- the Word32 of an Int's low 32 bits
narrowW32 :: Int -> Word32
narrowW32 x = W32 (int_andb x 4294967295)

instance Eq Word32 where
    W32 x == W32 y         =  x == y
    W32 x /= W32 y         =  x /= y

instance Ord Word32 where
    compare (W32 x) (W32 y) =  compare x y
    W32 x <  W32 y         =  x <  y
    W32 x <= W32 y         =  x <= y
    W32 x >  W32 y         =  x >  y
    W32 x >= W32 y         =  x >= y

instance Show Word32 where
    showsPrec p (W32 x)    =  showsPrec p x

instance Read Word32 where
    readsPrec p s          =  [(fromInteger x, r) | (x, r) <- readsPrec p s]

instance Num Word32 where
    W32 x + W32 y          =  narrowW32 (x + y)
    W32 x - W32 y          =  narrowW32 (x - y)
    W32 x * W32 y          =  narrowW32 (x * y)
    negate (W32 x)         =  narrowW32 (negate x)
    abs x                  =  x
    signum (W32 x)         =  W32 (signum x)
    fromInteger n          =  narrowW32 (fromInteger n)

instance Bounded Word32 where
    minBound               =  W32 0
    maxBound               =  W32 4294967295

instance Real Word32 where
    toRational (W32 x)     =  toRational x

instance Enum Word32 where
    succ x
      | x == maxBound      =  succError "Word32"
      | otherwise          =  x + 1
    pred x
      | x == minBound      =  predError "Word32"
      | otherwise          =  x - 1
    toEnum n
      | n >= 0 && n <= 4294967295 = W32 n
      | otherwise          =  toEnumError "Word32" n (minBound :: Word32, maxBound :: Word32)
    fromEnum (W32 x)       =  x
    enumFrom x             =  enumFromTo x maxBound
    enumFromThen x y       =  enumFromThenTo x y (if y >= x then maxBound else minBound)

instance Integral Word32 where
    quot (W32 x) (W32 y)   =  W32 (quot x y)
    rem (W32 x) (W32 y)    =  W32 (rem x y)
    div (W32 x) (W32 y)    =  W32 (quot x y)
    mod (W32 x) (W32 y)    =  W32 (rem x y)
    quotRem (W32 x) (W32 y) =  (W32 (quot x y), W32 (rem x y))
    divMod (W32 x) (W32 y) =  (W32 (quot x y), W32 (rem x y))
    toInteger (W32 x)      =  toInteger x

instance Ix Word32 where
    range (m, n)           =  [m .. n]
    index b@(W32 m, _) i@(W32 k)
      | inRange b i        =  k - m
      | otherwise          =  error "Ix.index: Index out of range."
    inRange (m, n) i       =  m <= i && i <= n

-- a shift's count of 32 or more gives 0 (23)
instance Bits Word32 where
    W32 x .&. W32 y        =  W32 (int_andb x y)
    W32 x .|. W32 y        =  W32 (int_orb x y)
    W32 x `xor` W32 y      =  W32 (int_xorb x y)
    complement (W32 x)     =  W32 (int_xorb x 4294967295)
    W32 x `shift` i
      | i >= 0             =  narrowW32 (int_lsl x i)
      | otherwise          =  W32 (int_lsr x (negate i))
    W32 x `shiftL` i       =  narrowW32 (int_lsl x i)
    W32 x `shiftR` i       =  W32 (int_lsr x i)
    W32 x `rotate` i       =  case i `mod` 32 of
                                0 -> W32 x
                                k -> narrowW32 (int_orb (int_lsl x k) (int_lsr x (32 - k)))
    bitSize _              =  32
    isSigned _             =  False

-- Word64: the VM's Word64.word, modulo 2^64 (D22)
instance Eq Word64 where
    (==)                   =  word64_eq
    (/=)                   =  word64_ne

instance Ord Word64 where
    compare x y
      | word64_lt x y      =  LT
      | word64_eq x y      =  EQ
      | otherwise          =  GT
    (<)                    =  word64_lt
    (<=)                   =  word64_le
    (>)                    =  word64_gt
    (>=)                   =  word64_ge

instance Show Word64 where
    showsPrec p x          =  showsPrec p (toInteger x)

instance Read Word64 where
    readsPrec p s          =  [(fromInteger x, r) | (x, r) <- readsPrec p s]

instance Num Word64 where
    (+)                    =  word64_add
    (-)                    =  word64_sub
    (*)                    =  word64_mul
    negate                 =  word64_neg
    abs x                  =  x
    signum x
      | word64_eq x 0      =  0
      | otherwise          =  1
    fromInteger            =  bits64

instance Bounded Word64 where
    minBound               =  word64_from_int 0
    maxBound               =  word64_from_int (-1)

instance Real Word64 where
    toRational x           =  toRational (toInteger x)

instance Enum Word64 where
    succ x
      | x == maxBound      =  succError "Word64"
      | otherwise          =  x + 1
    pred x
      | x == minBound      =  predError "Word64"
      | otherwise          =  x - 1
    toEnum n
      | n >= 0             =  word64_from_int n
      | otherwise          =  toEnumError "Word64" n (minBound :: Word64, maxBound :: Word64)
    fromEnum x
      | word64_le x (word64_from_int maxBound) = word64_to_int x
      | otherwise          =  fromEnumError "Word64" x
    enumFrom x             =  enumFromTo x maxBound
    enumFromThen x y       =  enumFromThenTo x y (if y >= x then maxBound else minBound)
    enumFromTo x y         =  if x > y then [] else up x
                              where up i = i : (if i == y then [] else up (i + 1))
    enumFromThenTo x y z   =  map fromInteger (enumFromThenTo (toInteger x) (toInteger y) (toInteger z))

instance Integral Word64 where
    quot                   =  word64_div
    rem                    =  word64_mod
    div                    =  word64_div
    mod                    =  word64_mod
    quotRem x y            =  (word64_div x y, word64_mod x y)
    divMod x y             =  (word64_div x y, word64_mod x y)
    toInteger x            =  toInteger (word64_to_int (word64_lsr x (word_from_int 32))) * 4294967296
                              + toInteger (word64_to_int (word64_andb x low32))

instance Ix Word64 where
    range (m, n)           =  [m .. n]
    index b@(m, _) i
      | inRange b i        =  fromEnum (i - m)
      | otherwise          =  error "Ix.index: Index out of range."
    inRange (m, n) i       =  m <= i && i <= n

-- a shift's count of 64 or more gives 0 (23)
instance Bits Word64 where
    (.&.)                  =  word64_andb
    (.|.)                  =  word64_orb
    xor                    =  word64_xorb
    complement             =  word64_notb
    x `shift` i
      | i >= 0             =  shiftL x i
      | otherwise          =  shiftR x (negate i)
    x `shiftL` i           =  word64_lsl x (count64 i)
    x `shiftR` i           =  word64_lsr x (count64 i)
    rotate                 =  rotate64
    bitSize _              =  64
    isSigned _             =  False
