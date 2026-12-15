-- Foreign.C.Types under a profile (--ffi-profile; the haskell2010 roadmap's M16b): each C type's size, alignment,
-- signedness and bounds, and the sizes and alignments of Foreign.Storable's that differ between Rune's targets,
-- StablePtr's among them (M16d), a line each, which hs/ffi/profiles holds to ffi/targets's facts of the profile's
-- layout and to its `expected`.
module Main (main) where

import Data.Bits (Bits, isSigned)
import Data.Int (Int64)
import Data.Word (Word64)
import Foreign.C.Types
import Foreign.Ptr
import Foreign.StablePtr (StablePtr, castPtrToStablePtr)
import Foreign.Storable

-- name, size, alignment, signedness, bounds
integral :: (Storable a, Bits a, Bounded a, Show a) => String -> a -> String
integral name x =
  unwords [name, show (sizeOf x), show (alignment x), if isSigned x then "signed" else "unsigned",
           show (minBound `asTypeOf` x), show (maxBound `asTypeOf` x)]

-- name, size, alignment, signedness by -1
numeric :: (Storable a, Num a, Ord a) => String -> a -> String
numeric name x = unwords [name, show (sizeOf x), show (alignment x), if (-1) `asTypeOf` x < 0 then "signed" else "unsigned"]

-- name, size, alignment
stored :: Storable a => String -> a -> String
stored name x = unwords [name, show (sizeOf x), show (alignment x)]

main :: IO ()
main = mapM_ putStrLn
  [ integral "CChar" (0 :: CChar), integral "CSChar" (0 :: CSChar), integral "CUChar" (0 :: CUChar)
  , integral "CShort" (0 :: CShort), integral "CUShort" (0 :: CUShort)
  , integral "CInt" (0 :: CInt), integral "CUInt" (0 :: CUInt)
  , integral "CLong" (0 :: CLong), integral "CULong" (0 :: CULong)
  , integral "CPtrdiff" (0 :: CPtrdiff), integral "CSize" (0 :: CSize), integral "CWchar" (0 :: CWchar)
  , integral "CSigAtomic" (0 :: CSigAtomic)
  , integral "CLLong" (0 :: CLLong), integral "CULLong" (0 :: CULLong)
  , integral "CIntPtr" (0 :: CIntPtr), integral "CUIntPtr" (0 :: CUIntPtr)
  , integral "CIntMax" (0 :: CIntMax), integral "CUIntMax" (0 :: CUIntMax)
  , numeric "CClock" (0 :: CClock), numeric "CTime" (0 :: CTime)
  , numeric "CFloat" (0 :: CFloat), numeric "CDouble" (0 :: CDouble)
  , stored "Ptr" (nullPtr :: Ptr ()), stored "FunPtr" (nullFunPtr :: FunPtr (IO ()))
  , stored "StablePtr" (castPtrToStablePtr nullPtr :: StablePtr ())
  , integral "IntPtr" (0 :: IntPtr), integral "WordPtr" (0 :: WordPtr)
  , stored "Int" (0 :: Int), stored "Int64" (0 :: Int64), stored "Word64" (0 :: Word64), stored "Double" (0 :: Double)
  , "nullPtr " ++ show (nullPtr :: Ptr ())
  ]
