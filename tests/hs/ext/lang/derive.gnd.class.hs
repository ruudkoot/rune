-- GeneralizedNewtypeDeriving: a class of the program's own derived for newtypes, one over a type variable whose
-- derived context is the class at it, one over another newtype that derives it too, and one by the newtype strategy
-- named beside a stock clause (DerivingStrategies); each instance the field's, cast whole (D37). GHC 9.4.7 prints
-- the same.
module Main (main) where

class Describe a where
  describe :: a -> String
  name' :: a -> String
  name' _ = "thing"

instance Describe Int where
  describe n = "the number " ++ show n
  name' _ = "int"

instance Describe a => Describe [a] where
  describe xs = "[" ++ concatMap describe xs ++ "]"

newtype Box a = Box a deriving Describe

newtype Count = Count Int deriving Describe

newtype Tally = Tally Count deriving Describe

newtype Score = Score [Int]
  deriving stock (Show)
  deriving newtype (Describe)

main :: IO ()
main = do
  putStrLn (describe (Box (3 :: Int)))
  putStrLn (describe (Box [Box (1 :: Int)]) ++ " " ++ name' (Box (0 :: Int)))
  putStrLn (describe (Tally (Count 7)) ++ " " ++ name' (Tally (Count 7)))
  print (Score [1, 2])
  putStrLn (describe (Score [1, 2]))
