-- StrictData (GHC's strict.rst): the fields of the module's data types
-- strict unless marked lazy, `~t`, also a record's; a newtype's field is
-- not, nor are patterns. The last line builds a value of a strict field
-- from a bottom. GHC 9.4.7 prints the same and ends the same.
module Main (main) where

data T = T Int Int
data L = L ~Int Int
data R = R { rx :: Int, ry :: ~Int }
data I = Int :* ~Int
newtype N = N Int

firstL :: L -> Int
firstL (L _ b) = b

main :: IO ()
main = do
  print (firstL (L undefined 1))
  print (rx (R 2 undefined))
  print (case 3 :* undefined of a :* _ -> a)
  print (case N undefined of N _ -> 4)
  print (seq (T 1) (5 :: Int))
  print (case T 6 7 of T a b -> a + b)
  print (case T undefined 8 of T _ b -> b)
