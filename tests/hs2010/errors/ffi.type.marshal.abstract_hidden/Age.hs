module Age (Age, age) where

newtype Age = Age Int

instance Show Age where
  showsPrec p (Age n) = showsPrec p n

foreign import ccall "stdlib.h labs" ownLabs :: Age -> Age

age :: Int -> Age
age n = ownLabs (Age n)
