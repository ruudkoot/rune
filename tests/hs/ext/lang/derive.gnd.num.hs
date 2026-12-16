-- GeneralizedNewtypeDeriving (the haskell2010 roadmap's M21b): a newtype over Int derives Num through its field's
-- instance, its dictionary Int's cast whole (D37), beside Eq, Ord and Show, which stay stock (E5's P18n), so that
-- show writes the constructor; GHC 9.4.7 prints the same.
module Main (main) where

newtype Age = Age Int deriving (Eq, Ord, Show, Num)

older :: Age -> Age
older a = a + 1

main :: IO ()
main = do
  print (older (Age 41))
  print (Age 3 * 4 - 2, negate (Age 5), abs (Age (-7)), signum (Age 9))
  print (fromInteger 12 :: Age)
  print (Age 1 < Age 2, Age 3 == 3)
