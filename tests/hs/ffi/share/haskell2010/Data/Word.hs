-- A test's sliver of Data.Word (tests/hs/ffi; the haskell2010 roadmap's M15),
-- not the Report's chapter 30: the types as newtypes of Int, without
-- their modular arithmetic, so that a foreign declaration passes C's
-- integers of their widths (HsForeign's basic types, by this module's name)
-- until M14 writes the module; their constructors exported for the
-- sliver's FfiSliver. The FFI's tests give rhc a share of share/rhc and
-- this directory, a file of share/rhc first.

module Data.Word (
    Word8(W8), Word16(W16), Word32(W32), Word64(W64)
  ) where

newtype Word8 = W8 Int
instance Eq Word8 where
  W8 a == W8 b  =  a == b
instance Ord Word8 where
  compare (W8 a) (W8 b)  =  compare a b
instance Show Word8 where
  showsPrec p (W8 n)  =  showsPrec p n
instance Num Word8 where
  W8 a + W8 b  =  W8 (a + b)
  W8 a - W8 b  =  W8 (a - b)
  W8 a * W8 b  =  W8 (a * b)
  negate (W8 a)  =  W8 (negate a)
  abs (W8 a)  =  W8 (abs a)
  signum (W8 a)  =  W8 (signum a)
  fromInteger n  =  W8 (fromInteger n)

newtype Word16 = W16 Int
instance Eq Word16 where
  W16 a == W16 b  =  a == b
instance Ord Word16 where
  compare (W16 a) (W16 b)  =  compare a b
instance Show Word16 where
  showsPrec p (W16 n)  =  showsPrec p n
instance Num Word16 where
  W16 a + W16 b  =  W16 (a + b)
  W16 a - W16 b  =  W16 (a - b)
  W16 a * W16 b  =  W16 (a * b)
  negate (W16 a)  =  W16 (negate a)
  abs (W16 a)  =  W16 (abs a)
  signum (W16 a)  =  W16 (signum a)
  fromInteger n  =  W16 (fromInteger n)

newtype Word32 = W32 Int
instance Eq Word32 where
  W32 a == W32 b  =  a == b
instance Ord Word32 where
  compare (W32 a) (W32 b)  =  compare a b
instance Show Word32 where
  showsPrec p (W32 n)  =  showsPrec p n
instance Num Word32 where
  W32 a + W32 b  =  W32 (a + b)
  W32 a - W32 b  =  W32 (a - b)
  W32 a * W32 b  =  W32 (a * b)
  negate (W32 a)  =  W32 (negate a)
  abs (W32 a)  =  W32 (abs a)
  signum (W32 a)  =  W32 (signum a)
  fromInteger n  =  W32 (fromInteger n)

newtype Word64 = W64 Int
instance Eq Word64 where
  W64 a == W64 b  =  a == b
instance Ord Word64 where
  compare (W64 a) (W64 b)  =  compare a b
instance Show Word64 where
  showsPrec p (W64 n)  =  showsPrec p n
instance Num Word64 where
  W64 a + W64 b  =  W64 (a + b)
  W64 a - W64 b  =  W64 (a - b)
  W64 a * W64 b  =  W64 (a * b)
  negate (W64 a)  =  W64 (negate a)
  abs (W64 a)  =  W64 (abs a)
  signum (W64 a)  =  W64 (signum a)
  fromInteger n  =  W64 (fromInteger n)
