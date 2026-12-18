-- rows: lib.databits.inst.bitsint lib.dataint.export.int lib.dataint.int.range lib.dataint.data.int lib.dataint.inst.bitsint lib.dataint.inst.boundedint lib.dataint.inst.enumint lib.dataint.inst.eqint lib.dataint.inst.integralint lib.dataint.inst.ixint lib.dataint.inst.numint lib.dataint.inst.ordint lib.dataint.inst.readint lib.dataint.inst.realint lib.dataint.inst.showint
-- Report 2010 15 and 18: Data.Int exports Int with its instances, Bits among them; Int's range is at least
-- [-2^29 .. 2^29-1], on rhc's VM 63 bits (tests/hs2010/readings.md's N6, D21 and D22), its arithmetic modulo 2^63,
-- and its bits two's complement: a xorshift generator of 100,000 steps over .&., xor and the shifts, then each
-- instance's methods once. GHC's Int is 64 bits: the loop's value is GHC's with each shiftL's result sign-extended
-- from bit 62, as a 63-bit Int's is.
module Main (main) where

import qualified Data.Int as I
import Data.Bits
import Data.Ix (range, index, inRange)

-- a loop of Int's bits: xorshift
step :: I.Int -> I.Int
step x0 = let x1 = x0 `xor` (x0 `shiftL` 13)
              x2 = x1 `xor` (x1 `shiftR` 7)
          in x2 `xor` (x2 `shiftL` 17)

loop :: I.Int -> I.Int -> I.Int
loop 0 x = x
loop n x = loop (n - 1) (step x .&. complement 0)

main :: IO ()
main = do
  print (loop 100000 88172645463325252)
  let m = maxBound :: I.Int
  print (minBound :: I.Int, m, toInteger m >= 2 ^ 29 - 1, toInteger (minBound :: I.Int) <= negate (2 ^ 29), m + 1 == minBound)
  print (bitSize (0 :: I.Int), isSigned (0 :: I.Int), (-1 :: I.Int) `shiftR` 70, (1 :: I.Int) `shiftL` 62, (1 :: I.Int) `shiftL` 63)
  print ((12 :: I.Int) .&. 10, (12 :: I.Int) .|. 3, xor 12 (10 :: I.Int), complement (0 :: I.Int), rotate (1 :: I.Int) (-1),
         testBit (5 :: I.Int) 2, setBit (0 :: I.Int) 62, clearBit (-1 :: I.Int) 0, complementBit (6 :: I.Int) 1, bit 4 :: I.Int)
  print (read "-42" :: I.Int, show (5 :: I.Int), [1, 3 .. 9 :: I.Int], divMod (-7) (2 :: I.Int), quotRem (-7) (2 :: I.Int),
         toRational (3 :: I.Int), compare (1 :: I.Int) 2, (3 :: I.Int) == 3, succ (41 :: I.Int), fromEnum (7 :: I.Int))
  print (range (1, 4 :: I.Int), index (10, 20 :: I.Int) 13, inRange (0, 9 :: I.Int) 10, toInteger (minBound :: I.Int))
