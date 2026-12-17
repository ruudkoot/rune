-- rows: lib.dataint.export.int16 lib.dataint.export.int8 lib.dataint.data.int16 lib.dataint.data.int32 lib.dataint.data.int8 lib.dataint.export.int32 lib.dataint.inst.bitsint16 lib.dataint.inst.bitsint32 lib.dataint.inst.bitsint8 lib.dataint.inst.boundedint16 lib.dataint.inst.boundedint32 lib.dataint.inst.boundedint8 lib.dataint.inst.enumint16 lib.dataint.inst.enumint32 lib.dataint.inst.enumint8 lib.dataint.inst.eqint16 lib.dataint.inst.eqint32 lib.dataint.inst.eqint8 lib.dataint.inst.integralint16 lib.dataint.inst.integralint32 lib.dataint.inst.integralint8 lib.dataint.inst.ixint16 lib.dataint.inst.ixint32 lib.dataint.inst.ixint8 lib.dataint.inst.numint16 lib.dataint.inst.numint32 lib.dataint.inst.numint8 lib.dataint.inst.ordint16 lib.dataint.inst.ordint32 lib.dataint.inst.ordint8 lib.dataint.inst.readint16 lib.dataint.inst.readint32 lib.dataint.inst.readint8 lib.dataint.inst.realint16 lib.dataint.inst.realint32 lib.dataint.inst.realint8 lib.dataint.inst.showint16 lib.dataint.inst.showint32 lib.dataint.inst.showint8 lib.dataword.export.word16 lib.dataword.export.word8 lib.dataword.data.word16 lib.dataword.data.word32 lib.dataword.data.word8 lib.dataword.export.word32 lib.dataword.inst.bitsword16 lib.dataword.inst.bitsword32 lib.dataword.inst.bitsword8 lib.dataword.inst.boundedword16 lib.dataword.inst.boundedword32 lib.dataword.inst.boundedword8 lib.dataword.inst.enumword16 lib.dataword.inst.enumword32 lib.dataword.inst.enumword8 lib.dataword.inst.eqword16 lib.dataword.inst.eqword32 lib.dataword.inst.eqword8 lib.dataword.inst.integralword16 lib.dataword.inst.integralword32 lib.dataword.inst.integralword8 lib.dataword.inst.ixword16 lib.dataword.inst.ixword32 lib.dataword.inst.ixword8 lib.dataword.inst.numword16 lib.dataword.inst.numword32 lib.dataword.inst.numword8 lib.dataword.inst.ordword16 lib.dataword.inst.ordword32 lib.dataword.inst.ordword8 lib.dataword.inst.readword16 lib.dataword.inst.readword32 lib.dataword.inst.readword8 lib.dataword.inst.realword16 lib.dataword.inst.realword32 lib.dataword.inst.realword8 lib.dataword.inst.showword16 lib.dataword.inst.showword32 lib.dataword.inst.showword8 lib.dataix.inst.ixint16 lib.dataix.inst.ixint32 lib.dataix.inst.ixint8 lib.dataix.inst.ixword16 lib.dataix.inst.ixword32 lib.dataix.inst.ixword8 lib.databits.inst.bitsint16 lib.databits.inst.bitsint32 lib.databits.inst.bitsint8 lib.databits.inst.bitsword16 lib.databits.inst.bitsword32 lib.databits.inst.bitsword8 lib.dataint.modulo lib.dataword.modulo lib.dataint.shift.wide lib.dataword.shift.wide lib.dataint.coerce lib.dataint.enum lib.databits.bit lib.databits.bitsize lib.databits.clearbit lib.databits.complement lib.databits.complementbit lib.databits.dotampdot lib.databits.dotbardot lib.databits.issigned lib.databits.rotate lib.databits.rotatel lib.databits.rotater lib.databits.setbit lib.databits.shift lib.databits.shiftl lib.databits.shiftr lib.databits.testbit lib.databits.xor N6
-- Report 2010 15, 18 and 23: Data.Int's Int8, Int16 and Int32 and Data.Word's Word8, Word16 and Word32, with
-- their instances of Eq, Ord, Show, Read, Num, Bounded, Real, Enum, Integral, Ix and Bits: arithmetic modulo 2^n,
-- fromIntegral keeping the bits, shifts by the width or more 0 or -1 by the sign, a negative value's left shift 0
-- (tests/hs2010/readings.md's N6), and each method of Bits.
-- GHC 9.4.7 prints the same, but at minBound `quot` (-1) and its kin, which GHC raises and rhc gives minBound
-- (the haskell2010 roadmap's D21: the arithmetic is modulo 2^n, as 18 says).
module Main (main) where

import Data.Int
import Data.Word
import Data.Bits
import Data.Ix

main :: IO ()
main = do
  -- wrapping
  print (127 + 1 :: Int8, -128 - 1 :: Int8, 100 * 3 :: Int8, negate (-128) :: Int8, abs (-128) :: Int8)
  print (32767 + 1 :: Int16, 2147483647 + 1 :: Int32, (-2147483648) * (-1) :: Int32, 65536 * 65536 :: Int32)
  print (255 + 1 :: Word8, 0 - 1 :: Word8, 65535 + 1 :: Word16, 0 - 1 :: Word32, 65536 * 65536 :: Word32, 4294967295 * 4294967295 :: Word32)
  print (fromInteger (2^70 + 5) :: Int8, fromInteger (-1) :: Word16, fromIntegral (300 :: Int) :: Word8, fromIntegral (200 :: Word8) :: Int8)
  print (read "300" :: Int8, read "-1" :: Word8, read "  77" :: Word32, reads "12x" :: [(Int16, String)])
  print (minBound :: Int8, maxBound :: Int8, minBound :: Int16, maxBound :: Int16, minBound :: Int32, maxBound :: Int32)
  print (minBound :: Word8, maxBound :: Word8, maxBound :: Word16, maxBound :: Word32)
  -- division
  print (quot (-7) 2 :: Int8, rem (-7) 2 :: Int8, div (-7) 2 :: Int8, mod (-7) 2 :: Int8, quotRem (-7) 2 :: (Int16, Int16), divMod (-7) 2 :: (Int32, Int32))
  print (div 250 7 :: Word8, mod 250 7 :: Word8, quotRem 4000000000 3 :: (Word32, Word32), toInteger (maxBound :: Word32), toInteger (minBound :: Int32))
  print (rem (minBound :: Int8) (-1), mod (minBound :: Int16) (-1))
  -- Enum
  print (succ (5 :: Int8), pred (1 :: Word8), toEnum 65 :: Word8, fromEnum (-3 :: Int16), [250 ..] :: [Word8], [125 :: Int8 ..])
  print ([1, 3 .. 11] :: [Int8], [10, 8 .. 1] :: [Word16], take 3 [-126, -127 ..] :: [Int8], [5, 4 ..] :: [Word8])
  print (toRational (-5 :: Int8), realToFrac (3 :: Word16) :: Double, fromIntegral (maxBound :: Word32) :: Double)
  -- Ix
  print (range (3, 6 :: Word8), index (10, 20 :: Int16) 15, inRange (-5, 5 :: Int8) 6, rangeSize (0, 255 :: Word8))
  -- Bits
  print ((-1 :: Int8) `shiftL` 8, (-1 :: Int8) `shiftL` 7, (-128 :: Int8) `shiftR` 7, (-128 :: Int8) `shiftR` 8, (-1 :: Int8) `shiftR` 100)
  print ((1 :: Int8) `shiftL` 7, (255 :: Word8) `shiftL` 4, (255 :: Word8) `shiftR` 8, (200 :: Word8) `shift` (-3), (1 :: Word32) `shiftL` 31, (1 :: Word32) `shiftL` 32)
  print ((1 :: Int8) `rotate` 7, (-128 :: Int8) `rotate` 1, (-127 :: Int8) `rotateR` 1, (1 :: Word8) `rotate` (-1), (0x80000001 :: Word32) `rotateL` 4, (0x12345678 :: Int32) `rotate` 68)
  print (complement (0 :: Word8), complement (0 :: Int16), complement (5 :: Word32), (0xF0 :: Word8) .&. 0x3C, (0xF0 :: Word8) .|. 0x0F, (0xFF :: Word8) `xor` 0x0F)
  print (bit 7 :: Int8, bit 8 :: Word8, testBit (-1 :: Int32) 31, testBit (5 :: Word16) 2, setBit (0 :: Int16) 15, clearBit (-1 :: Int8) 7, complementBit (0 :: Word8) 0)
  print (bitSize (0 :: Int8), bitSize (0 :: Word16), bitSize (0 :: Int32), isSigned (0 :: Int8), isSigned (0 :: Word32))
  print (show (-5 :: Int8), showsPrec 7 (-5 :: Int16) "", compare (3 :: Word8) 200, max (-1 :: Int8) 1, (5 :: Word8) == 5, (5 :: Int32) /= 5)
  print (quot (minBound :: Int8) (-1), div (minBound :: Int32) (-1), quotRem (minBound :: Int16) (-1), divMod (minBound :: Int8) (-1))
  print ([minBound .. maxBound :: Int8] == map fromIntegral [-128 .. 127 :: Int], length [minBound .. maxBound :: Word16])
