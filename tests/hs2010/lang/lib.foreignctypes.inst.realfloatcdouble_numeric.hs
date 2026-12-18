-- rows: lib.foreignctypes.data.cclock lib.foreignctypes.data.cdouble lib.foreignctypes.data.cfile lib.foreignctypes.data.cfloat lib.foreignctypes.data.cfpos lib.foreignctypes.data.cjmpbuf lib.foreignctypes.data.ctime lib.foreignctypes.export.cclock lib.foreignctypes.export.cdouble lib.foreignctypes.export.cfile lib.foreignctypes.export.cfloat lib.foreignctypes.export.cfpos lib.foreignctypes.export.cjmpbuf lib.foreignctypes.export.ctime lib.foreignctypes.inst.enumcclock lib.foreignctypes.inst.enumcdouble lib.foreignctypes.inst.enumcfloat lib.foreignctypes.inst.enumctime lib.foreignctypes.inst.eqcclock lib.foreignctypes.inst.eqcdouble lib.foreignctypes.inst.eqcfloat lib.foreignctypes.inst.eqctime lib.foreignctypes.inst.floatingcdouble lib.foreignctypes.inst.floatingcfloat lib.foreignctypes.inst.fractionalcdouble lib.foreignctypes.inst.fractionalcfloat lib.foreignctypes.inst.numcclock lib.foreignctypes.inst.numcdouble lib.foreignctypes.inst.numcfloat lib.foreignctypes.inst.numctime lib.foreignctypes.inst.ordcclock lib.foreignctypes.inst.ordcdouble lib.foreignctypes.inst.ordcfloat lib.foreignctypes.inst.ordctime lib.foreignctypes.inst.readcclock lib.foreignctypes.inst.readcdouble lib.foreignctypes.inst.readcfloat lib.foreignctypes.inst.readctime lib.foreignctypes.inst.realcclock lib.foreignctypes.inst.realcdouble lib.foreignctypes.inst.realcfloat lib.foreignctypes.inst.realctime lib.foreignctypes.inst.realfloatcfloat lib.foreignctypes.inst.realfraccdouble lib.foreignctypes.inst.realfraccfloat lib.foreignctypes.inst.showcclock lib.foreignctypes.inst.showcdouble lib.foreignctypes.inst.showcfloat lib.foreignctypes.inst.showctime lib.foreignctypes.inst.storablecclock lib.foreignctypes.inst.storablecdouble lib.foreignctypes.inst.storablecfloat lib.foreignctypes.inst.storablectime lib.foreignstorable.inst.storablecclock lib.foreignstorable.inst.storablecdouble lib.foreignstorable.inst.storablecfloat lib.foreignstorable.inst.storablectime
-- Report 2010 28.1.2 to 28.1.4 (and 37's Storable instances): Foreign.C.Types' numeric types CClock and CTime, each
-- an instance of Eq, Ord, Num, Enum, Storable, Real, Show and Read; its floating types CFloat and CDouble, those and
-- Fractional, Floating, RealFrac and RealFloat; and CFile, CFpos and CJmpBuf, of no instance, the targets of
-- pointers. Each instance is its representation's (the haskell2010 roadmap's M16b), and what each line prints holds
-- under every profile (--ffi-profile). GHC 9.4.7 prints the same.
module Main (main) where

import Foreign.C.Types
import Foreign.Ptr (Ptr, nullPtr, plusPtr, minusPtr)
import Foreign.Storable
import Foreign.Marshal.Alloc (alloca)

say :: [String] -> IO ()
say = putStrLn . unwords

-- a value poked and peeked back, and Storable's size a multiple of its alignment
stores :: (Storable a, Eq a) => a -> IO Bool
stores x = alloca (\p -> poke p x >> peek p >>= \y -> return (y == x && sizeOf x `mod` alignment x == 0))

numeric :: (Real a, Enum a, Storable a, Show a, Read a) => String -> a -> IO ()
numeric name z = do
  let x = 100 `asTypeOf` z
      y = 7 `asTypeOf` z
  ok <- stores x
  say [name ++ ":", show ok, show (x == x), show (x /= y), show (compare x y), show (max x y), show (min x y)]
  say [show (x + y), show (x - y), show (x * y), show (negate y), show (abs (negate y)), show (signum (negate x)),
       show (fromInteger 42 `asTypeOf` z)]
  say [show (succ x), show (pred x), show (toEnum 65 `asTypeOf` z), show (fromEnum x), show [y .. 10],
       show (take 3 [x, 90 ..]), show (toRational x)]
  say [show x, showsPrec 11 (negate y) "", show (read "100" `asTypeOf` z), show (reads "-3 rest" `asTypeOf` [(z, "")])]

floating :: (RealFloat a, Enum a, Storable a, Show a, Read a) => String -> a -> IO ()
floating name z = do
  let x = 2.75 `asTypeOf` z
      y = 0.5 `asTypeOf` z
      inf = 1 / 0 `asTypeOf` z
      nan = 0 / 0 `asTypeOf` z
  ok <- stores x
  say [name ++ ":", show ok, show (x == x), show (nan == nan), show (compare x y), show (max x y), show (min x y)]
  -- Num and Fractional
  say [show (x + y), show (x - y), show (x * y), show (negate y), show (abs (negate x)), show (signum (negate x)),
       show (fromInteger 3 `asTypeOf` z), show (x / y), show (recip y), show (fromRational 0.125 `asTypeOf` z)]
  -- Enum and Real
  say [show (succ x), show (pred x), show (toEnum 65 `asTypeOf` z), show (fromEnum x), show [y, 1.0 .. 2.5],
       show (toRational x)]
  -- Floating
  say [show (sqrt 2.25 `asTypeOf` z), show (exp 0 `asTypeOf` z), show (log 1 `asTypeOf` z), show (y ** 2),
       show (logBase 2 8 `asTypeOf` z), show (sin 0 `asTypeOf` z), show (cos 0 `asTypeOf` z), show (atan 0 `asTypeOf` z),
       show (pi > (3.14 `asTypeOf` z) && pi < 3.15), show (abs (sin (pi / 2) - 1) < (1e-6 `asTypeOf` z))]
  -- RealFrac
  say [show (properFraction x `asTypeOf` (0 :: Int, z)), show (truncate x :: Integer), show (round x :: Integer),
       show (round (2.5 `asTypeOf` z) :: Integer), show (ceiling x :: Integer), show (floor (negate x) :: Integer)]
  -- RealFloat
  say [show (floatRadix z), show (floatDigits z), show (isNaN nan), show (isInfinite inf), show (isNaN x),
       show (isNegativeZero (negate 0 `asTypeOf` z)), show (isIEEE z), show (decodeFloat y),
       show (significand x), show (exponent x), show (scaleFloat 2 y), show (encodeFloat 3 (-1) `asTypeOf` z),
       show (atan2 1 1 == (pi / 4 `asTypeOf` z))]
  -- Show and Read
  say [show x, showsPrec 11 (negate y) "", show (read "1.5" `asTypeOf` z), show (reads "0.25 rest" `asTypeOf` [(z, "")]),
       show (read (show x) == x)]

main :: IO ()
main = do
  numeric "CClock" (CClock 0)
  numeric "CTime" (CTime 0)
  floating "CFloat" (CFloat 0)
  floating "CDouble" (CDouble 0)
  -- the constructors, the representation's values through the newtype both ways
  say [show (case CDouble 1.5 * 2 of CDouble d -> d), show (case CTime 3 + 4 of CTime t -> toInteger t),
       show (CFloat (realToFrac (0.25 :: Double)))]
  -- the other types, pointers' targets alone
  let file = nullPtr :: Ptr CFile
      pos = nullPtr `plusPtr` 16 :: Ptr CFpos
      buf = nullPtr :: Ptr CJmpBuf
  say [show (file == nullPtr), show (pos `minusPtr` file), show (buf == nullPtr)]
