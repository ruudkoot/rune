-- rows: lib.databits.class.bits lib.databits.export.bits lib.databits.superclass
-- Report 2010 15: Data.Bits exports the class Bits, class Num a => Bits a, with its methods; a program's instance
-- that gives the methods the class has no default for takes bit, testBit, setBit, clearBit, complementBit, shiftL,
-- shiftR, rotateL and rotateR from the class, over its Num superclass (bit's 1 and testBit's comparison).
module Main (main) where

import Data.Bits (Bits ((.&.), (.|.), xor, complement, shift, rotate, bit, setBit, clearBit, complementBit, testBit,
                        bitSize, isSigned, shiftL, shiftR, rotateL, rotateR))

newtype Flags = Flags Integer deriving (Eq, Show)

instance Num Flags where
  Flags a + Flags b = Flags (a + b)
  Flags a - Flags b = Flags (a - b)
  Flags a * Flags b = Flags (a * b)
  abs (Flags a) = Flags (abs a)
  signum (Flags a) = Flags (signum a)
  fromInteger = Flags

instance Bits Flags where
  Flags a .&. Flags b = Flags (a .&. b)
  Flags a .|. Flags b = Flags (a .|. b)
  xor (Flags a) (Flags b) = Flags (xor a b)
  complement (Flags a) = Flags (complement a)
  shift (Flags a) n = Flags (shift a n)
  rotate (Flags a) n = Flags (shift a n)
  bitSize _ = error "Flags: no fixed size"
  isSigned _ = False

infixl 5 .||.
(.||.) :: Bits a => a -> a -> a
(.||.) = (.|.)

main :: IO ()
main = do
  print (bit 3 :: Flags, testBit (Flags 5) 2, setBit (Flags 0) 4, clearBit (Flags 7) 0, complementBit (Flags 1) 1)
  print (shiftL (Flags 1) 8, shiftR (Flags 256) 4, rotateL (Flags 3) 1, rotateR (Flags 8) 2, isSigned (Flags 0))
  print (Flags 1 .||. Flags 2 .&. Flags 3, 6 .&. 3 .|. (8 :: Integer), xor 5 (3 :: Integer) `shiftL` 1)
