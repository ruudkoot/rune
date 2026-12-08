-- Module Data.Bits, chapter 15 of the Haskell 2010 Report, which prints no
-- code for it: base 4.3's class and default methods, its instance for
-- Integer in portable Haskell, and rhc's instance for Int over Core's int
-- bit primitives (the haskell2010 roadmap's D22, M14), as provenance.tsv
-- says. A modified version of base, which does not define Haskell 2010:
-- LICENSE says what was changed.

module Data.Bits (
    Bits((.&.), (.|.), xor, complement, shift, rotate, bit, setBit,
         clearBit, complementBit, testBit, bitSize, isSigned,
         shiftL, shiftR, rotateL, rotateR)
    ) where

import PreludeRuntime2010 (int_andb, int_orb, int_xorb, int_notb,
                           int_lsl, int_lsr, int_asr)
                           -- Core's int bit primitives (D22's B, M11)

infixl 8 `shift`, `rotate`, `shiftL`, `shiftR`, `rotateL`, `rotateR`
infixl 7 .&.
infixl 6 `xor`
infixl 5 .|.

-- Bits are numbered from 0, bit 0 the least significant. The minimal
-- complete definition is .&., .|., xor, complement, shift or shiftL and
-- shiftR, rotate or rotateL and rotateR, bitSize and isSigned (15); the
-- defaults are base 4.3's, which the text does not give.
class Num a => Bits a where
    (.&.), (.|.), xor :: a -> a -> a
    complement        :: a -> a
    shift             :: a -> Int -> a
    rotate            :: a -> Int -> a
    bit               :: Int -> a
    setBit            :: a -> Int -> a
    clearBit          :: a -> Int -> a
    complementBit     :: a -> Int -> a
    testBit           :: a -> Int -> Bool
    bitSize           :: a -> Int
    isSigned          :: a -> Bool
    shiftL, shiftR    :: a -> Int -> a
    rotateL, rotateR  :: a -> Int -> a

    x `shift` i | i < 0     = x `shiftR` (-i)
                | i > 0     = x `shiftL` i
                | otherwise = x
    x `rotate` i | i < 0     = x `rotateR` (-i)
                 | i > 0     = x `rotateL` i
                 | otherwise = x
    bit i               = 1 `shiftL` i
    x `setBit` i        = x .|. bit i
    x `clearBit` i      = x .&. complement (bit i)
    x `complementBit` i = x `xor` bit i
    x `testBit` i       = (x .&. bit i) /= 0
    x `shiftL` i        = x `shift` i
    x `shiftR` i        = x `shift` (-i)
    x `rotateL` i       = x `rotate` i
    x `rotateR` i       = x `rotate` (-i)

-- Int, 63 bits (D22): Core's primitives, which give 0 for a left shift and
-- 0 or -1 for a right one of the width or more, as 18 says (D21's reading)
instance Bits Int where
    (.&.)           =  int_andb
    (.|.)           =  int_orb
    xor             =  int_xorb
    complement      =  int_notb
    x `shift` i
      | i >= 0      =  int_lsl x i
      | otherwise   =  int_asr x (negate i)
    x `shiftL` i    =  int_lsl x i
    x `shiftR` i    =  int_asr x i
    x `rotate` i    =  case i `mod` 63 of
                         0 -> x
                         n -> int_orb (int_lsl x n) (int_lsr x (63 - n))
    bitSize _       =  63
    isSigned _      =  True

-- Integer, two's complement of unbounded width, in base 4.3's portable
-- Haskell (Data/Bits.hs, the instance outside GHC), since the VM's own bit
-- operations on IntInf are GMP's (D22)
instance Bits Integer where
    x .&. y   | x < 0 && y < 0 = complement (complement x `posOr` complement y)
              | otherwise      = x `posAnd` y
    x .|. y   | x < 0 || y < 0 = complement (complement x `posAnd` complement y)
              | otherwise      = x `posOr` y
    x `xor` y | x < 0 && y < 0 = complement x `posXOr` complement y
              | x < 0          = complement (complement x `posXOr` y)
              |          y < 0 = complement (x `posXOr` complement y)
              | otherwise      = x `posXOr` y
    complement a = -1 - a
    shift x i | i >= 0    = x * 2^i
              | otherwise = x `div` 2^(-i)
    rotate x i = shift x i
    bitSize _  = error "Data.Bits.bitSize(Integer)"
    isSigned _ = True

posAnd, posOr, posXOr :: Integer -> Integer -> Integer
posAnd x y   = fromInts (zipWith (.&.) (toInts x) (toInts y))
posOr x y    = fromInts (longZipWith (.|.) (toInts x) (toInts y))
posXOr x y   = fromInts (longZipWith xor (toInts x) (toInts y))

longZipWith :: (a -> a -> a) -> [a] -> [a] -> [a]
longZipWith _ xs [] = xs
longZipWith _ [] ys = ys
longZipWith f (x:xs) (y:ys) = f x y : longZipWith f xs ys

toInts :: Integer -> [Int]
toInts n
    | n == 0    = []
    | otherwise = mkInt (n `mod` numInts) : toInts (n `div` numInts)
  where mkInt m | m > toInteger (maxBound :: Int) = fromInteger (m - numInts)
                | otherwise                       = fromInteger m

fromInts :: [Int] -> Integer
fromInts = foldr catInt 0
    where catInt d n = (if d < 0 then n + 1 else n) * numInts + toInteger d

numInts :: Integer
numInts = toInteger (maxBound :: Int) - toInteger (minBound :: Int) + 1
