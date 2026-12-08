-- DerivingVia of a class of two parameters (MultiParamTypeClasses): `deriving (Convert Bool) via Int` reuses the
-- instance `Convert Bool Int` for a newtype of Int, its dictionary cast whole (D37), and a second clause derives
-- the class at another first type by GND. GHC 9.4.7 prints the same.
module Main (main) where

class Convert a b where
  convert :: a -> b

instance Convert Bool Int where
  convert b = if b then 1 else 0

instance Convert Char Int where
  convert = fromEnum

newtype Age = Age Int deriving (Show)
  deriving (Convert Bool) via Int
  deriving newtype (Convert Char)

main :: IO ()
main = do
  print (convert True :: Age)
  print (map convert [False, True] :: [Age])
  print (convert 'A' :: Age)
