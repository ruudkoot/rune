-- DeriveAnyClass of a class of two parameters (MultiParamTypeClasses): `deriving (Describe Int)` gives a data type
-- the class's defaults at `Describe Int Box`, its context its superclass's at the same types, and a type of a
-- parameter derives it with the variable left. GHC 9.4.7 prints the same.
module Main (main) where

class Show b => Describe a b where
  describe :: a -> b -> String
  describe _ b = "a " ++ show b

instance Describe Int Int where
  describe a b = show (a + b)

data Box = Box deriving (Show, Describe Int)

data Wrap a = Wrap a deriving (Show, Describe Bool)

main :: IO ()
main = do
  putStrLn (describe (1 :: Int) (2 :: Int))
  putStrLn (describe (1 :: Int) Box)
  putStrLn (describe True (Wrap 'x'))
