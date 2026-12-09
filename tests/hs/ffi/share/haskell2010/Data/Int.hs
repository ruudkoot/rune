-- A test's sliver of Data.Int (tests/hs/ffi; the haskell2010 roadmap's M15),
-- not the Report's chapter 26: the types as newtypes of Int, without
-- their modular arithmetic, so that a foreign declaration passes C's
-- integers of their widths (HsForeign's basic types, by this module's name)
-- until M14 writes the module; their constructors exported for the
-- sliver's FfiSliver. The FFI's tests give rhc a share of share/rhc and
-- this directory, a file of share/rhc first.

module Data.Int (
    Int8(I8), Int16(I16), Int32(I32), Int64(I64)
  ) where

newtype Int8 = I8 Int
instance Eq Int8 where
  I8 a == I8 b  =  a == b
instance Ord Int8 where
  compare (I8 a) (I8 b)  =  compare a b
instance Show Int8 where
  showsPrec p (I8 n)  =  showsPrec p n
instance Num Int8 where
  I8 a + I8 b  =  I8 (a + b)
  I8 a - I8 b  =  I8 (a - b)
  I8 a * I8 b  =  I8 (a * b)
  negate (I8 a)  =  I8 (negate a)
  abs (I8 a)  =  I8 (abs a)
  signum (I8 a)  =  I8 (signum a)
  fromInteger n  =  I8 (fromInteger n)

newtype Int16 = I16 Int
instance Eq Int16 where
  I16 a == I16 b  =  a == b
instance Ord Int16 where
  compare (I16 a) (I16 b)  =  compare a b
instance Show Int16 where
  showsPrec p (I16 n)  =  showsPrec p n
instance Num Int16 where
  I16 a + I16 b  =  I16 (a + b)
  I16 a - I16 b  =  I16 (a - b)
  I16 a * I16 b  =  I16 (a * b)
  negate (I16 a)  =  I16 (negate a)
  abs (I16 a)  =  I16 (abs a)
  signum (I16 a)  =  I16 (signum a)
  fromInteger n  =  I16 (fromInteger n)

newtype Int32 = I32 Int
instance Eq Int32 where
  I32 a == I32 b  =  a == b
instance Ord Int32 where
  compare (I32 a) (I32 b)  =  compare a b
instance Show Int32 where
  showsPrec p (I32 n)  =  showsPrec p n
instance Num Int32 where
  I32 a + I32 b  =  I32 (a + b)
  I32 a - I32 b  =  I32 (a - b)
  I32 a * I32 b  =  I32 (a * b)
  negate (I32 a)  =  I32 (negate a)
  abs (I32 a)  =  I32 (abs a)
  signum (I32 a)  =  I32 (signum a)
  fromInteger n  =  I32 (fromInteger n)

newtype Int64 = I64 Int
instance Eq Int64 where
  I64 a == I64 b  =  a == b
instance Ord Int64 where
  compare (I64 a) (I64 b)  =  compare a b
instance Show Int64 where
  showsPrec p (I64 n)  =  showsPrec p n
instance Num Int64 where
  I64 a + I64 b  =  I64 (a + b)
  I64 a - I64 b  =  I64 (a - b)
  I64 a * I64 b  =  I64 (a * b)
  negate (I64 a)  =  I64 (negate a)
  abs (I64 a)  =  I64 (abs a)
  signum (I64 a)  =  I64 (signum a)
  fromInteger n  =  I64 (fromInteger n)
