-- rows: lib.databits.inst.bitsword lib.dataix.inst.ixword lib.dataword.export.word lib.dataword.data.word lib.dataword.inst.bitsword lib.dataword.inst.boundedword lib.dataword.inst.enumword lib.dataword.inst.eqword lib.dataword.inst.integralword lib.dataword.inst.ixword lib.dataword.inst.numword lib.dataword.inst.ordword lib.dataword.inst.readword lib.dataword.inst.realword lib.dataword.inst.showword lib.dataword.size N6
-- Report 2010 15, 19 and 23: Data.Word's Word, unsigned and of Int's size, which on rhc's VM is 63 bits
-- (tests/hs2010/readings.md's N6, D22): its instances of Eq, Ord, Show, Read, Num, Bounded, Real, Enum,
-- Integral, Ix and Bits, arithmetic modulo 2^63. GHC's Word is 64 bits: the values here are a 63-bit Word's, each
-- worked by hand.
module Main (main) where

import Data.Word
import Data.Bits
import Data.Ix

main :: IO ()
main = do
  print (maxBound :: Word, minBound :: Word, maxBound + 1 :: Word, 0 - 1 :: Word, negate 1 :: Word, fromInteger (2^63 + 5) :: Word, fromInteger (-2) :: Word)
  print ((2^62 :: Word) * 2, (2^62 :: Word) + 2^62, (3037000499 :: Word) * 3037000499, div (maxBound :: Word) 7, mod (maxBound :: Word) 1000, toInteger (maxBound :: Word))
  print (compare (2^62 :: Word) 1, (2^62 :: Word) > 5, (7 :: Word) == 7, read "9223372036854775807" :: Word, read "9223372036854775808" :: Word, show (2^62 + 1 :: Word))
  print (complement 0 :: Word, (1 :: Word) `shiftL` 62, (1 :: Word) `shiftL` 63, (maxBound :: Word) `shiftR` 62, (maxBound :: Word) `shiftR` 63, (12 :: Word) `shift` (-2))
  print ((1 :: Word) `rotate` (-1), (2^62 :: Word) `rotateL` 1, (5 :: Word) `rotate` 63, bit 62 :: Word, testBit (maxBound :: Word) 62, bitSize (0 :: Word), isSigned (0 :: Word))
  print ((0xF0F0 :: Word) .&. 0xFF00, (0xF0F0 :: Word) .|. 0x0F0F, (maxBound :: Word) `xor` 1, fromIntegral (maxBound :: Word) :: Integer, fromIntegral (-1 :: Int) :: Word)
  print (toEnum 9 :: Word, fromEnum (99 :: Word), [maxBound - 2 :: Word ..], take 3 [0, 2^61 ..] :: [Word], range (2^62 - 1, 2^62 + 1 :: Word), index (5, 9 :: Word) 7)
