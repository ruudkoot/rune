-- rows: lib.databits.inst.bitsint64 lib.databits.inst.bitsword64 lib.dataint.data.int64 lib.dataint.export.int64 lib.dataint.inst.bitsint64 lib.dataint.inst.boundedint64 lib.dataint.inst.enumint64 lib.dataint.inst.eqint64 lib.dataint.inst.integralint64 lib.dataint.inst.ixint64 lib.dataint.inst.numint64 lib.dataint.inst.ordint64 lib.dataint.inst.readint64 lib.dataint.inst.realint64 lib.dataint.inst.showint64 lib.dataix.inst.ixint64 lib.dataix.inst.ixword64 lib.dataword.data.word64 lib.dataword.export.word64 lib.dataword.inst.bitsword64 lib.dataword.inst.boundedword64 lib.dataword.inst.enumword64 lib.dataword.inst.eqword64 lib.dataword.inst.integralword64 lib.dataword.inst.ixword64 lib.dataword.inst.numword64 lib.dataword.inst.ordword64 lib.dataword.inst.readword64 lib.dataword.inst.realword64 lib.dataword.inst.showword64
-- Report 2010 15, 18, 19 and 23: Data.Word's Word64 and Data.Int's Int64, 64 bits on a VM whose Int has 63: their
-- instances of Eq, Ord, Show, Read, Num, Bounded, Real, Enum, Integral, Ix and Bits, arithmetic modulo 2^64, reads
-- and literals past 2^63, shifts and rotations at and past 64, and conversions. GHC 9.4.7 prints the same, but at
-- minBound `quot` (-1) and its kin, which GHC raises and rhc gives minBound (the haskell2010 roadmap's D21).
module Main (main) where

import Data.Int
import Data.Word
import Data.Bits
import Data.Ix

main :: IO ()
main = do
  -- Word64: the range past 63 bits
  print (maxBound :: Word64, minBound :: Word64, fromInteger (2^64 - 1) :: Word64, fromInteger (2^64) :: Word64, fromInteger (-1) :: Word64)
  print (maxBound - 1 + 2 :: Word64, (2^63 :: Word64) * 2, (2^32 + 3 :: Word64) * (2^32 + 5), 0 - 1 :: Word64, negate 5 :: Word64)
  print (div (maxBound :: Word64) 3, mod (maxBound :: Word64) 1000, quotRem (2^63 + 7 :: Word64) 10, toInteger (2^63 :: Word64))
  print (compare (2^63 :: Word64) 1, (2^63 :: Word64) > 2^62, max (2^64 - 1 :: Word64) 0, (2^63 :: Word64) == 2^63, (5 :: Word64) /= 5)
  print (read "18446744073709551615" :: Word64, read "18446744073709551616" :: Word64, read "-1" :: Word64)
  print (complement 0 :: Word64, (2^63 :: Word64) `shiftR` 63, (1 :: Word64) `shiftL` 63, (1 :: Word64) `shiftL` 64, (maxBound :: Word64) `shiftR` 64)
  print ((0x8000000000000001 :: Word64) `rotate` 1, (1 :: Word64) `rotate` (-1), (0x123456789ABCDEF0 :: Word64) `rotateR` 12, bit 63 :: Word64, testBit (maxBound :: Word64) 63)
  print ((0xFF00FF00FF00FF00 :: Word64) .&. 0x0FF00FF00FF00FF0, (0xFF00FF00FF00FF00 :: Word64) .|. 0xFF, (0xFFFFFFFFFFFFFFFF :: Word64) `xor` 0xF0F0F0F0F0F0F0F0)
  print (bitSize (0 :: Word64), isSigned (0 :: Word64), fromIntegral (2^64 - 1 :: Word64) :: Int64, fromIntegral (-2 :: Int64) :: Word64)
  print (toEnum 5 :: Word64, fromEnum (12345 :: Word64), [2^64 - 3 ..] :: [Word64], take 3 [0, 2^62 ..] :: [Word64], succ (2^63 :: Word64))
  print (range (2^63 - 1, 2^63 + 1 :: Word64), index (2^63, 2^63 + 9 :: Word64) (2^63 + 4), inRange (0, 2^63 :: Word64) (2^64 - 1))
  -- Int64
  print (maxBound :: Int64, minBound :: Int64, maxBound + 1 :: Int64, minBound - 1 :: Int64, (2^62 :: Int64) * 4, negate (minBound :: Int64), abs (minBound :: Int64))
  print (fromInteger (2^63) :: Int64, fromInteger (2^64 + 5) :: Int64, fromInteger (-(2^63) - 1) :: Int64, toInteger (minBound :: Int64), toInteger (-1 :: Int64))
  print (quot (-7) 2 :: Int64, rem (-7) 2 :: Int64, div (-7) 2 :: Int64, mod (-7) 2 :: Int64, divMod (minBound :: Int64) 7, quotRem (maxBound :: Int64) (-3))
  print (compare (minBound :: Int64) 0, (-1 :: Int64) < 0, (2^62 :: Int64) > (-(2^62)), signum (minBound :: Int64), signum (0 :: Int64), signum (2^62 :: Int64))
  print (read "-9223372036854775808" :: Int64, read "9223372036854775808" :: Int64, show (minBound :: Int64), showsPrec 7 (-5 :: Int64) "")
  print ((-1 :: Int64) `shiftL` 64, (-1 :: Int64) `shiftL` 63, (minBound :: Int64) `shiftR` 63, (minBound :: Int64) `shiftR` 64, (-1 :: Int64) `shiftR` 100, (minBound :: Int64) `shift` (-1))
  print ((minBound :: Int64) `rotate` 1, (1 :: Int64) `rotateR` 1, (0x123456789ABCDEF0 :: Int64) `rotate` 68, complement (0 :: Int64), testBit (minBound :: Int64) 63, bit 63 :: Int64)
  print (bitSize (0 :: Int64), isSigned (0 :: Int64), toEnum (-5) :: Int64, fromEnum (-12345 :: Int64), take 3 [maxBound - 1 :: Int64 ..], [minBound, minBound + 2^62 .. 0 :: Int64])
  print (range (-2, 2 :: Int64), index (minBound, maxBound :: Int64) (minBound + 7), toRational (minBound :: Int64), fromIntegral (minBound :: Int64) :: Double)
  print (realToFrac (2^64 - 1 :: Word64) :: Double, truncate (1.5e19 :: Double) :: Word64, round (-9.2e18 :: Double) :: Int64)
  print (quot (minBound :: Int64) (-1), div (minBound :: Int64) (-1), quotRem (minBound :: Int64) (-1), divMod (minBound :: Int64) (-1))
