-- DerivingVia, classes with superclasses: the methods are the via type's instance's, the superclasses' dictionaries
-- the instance's own type's, never the via type's (D37): a newtype and a data type with their own Show, a derived
-- context over a parameter, and a hand-written Eq under an Ord derived via. GHC 9.4.7 prints the same.
module Main (main) where

class Show a => Pretty a where
  pretty :: a -> String

both :: Pretty a => a -> String
both x = show x ++ " | " ++ pretty x

newtype Loud = Loud Int

instance Show Loud where
  show (Loud n) = "Loud " ++ show n

instance Pretty Loud where
  pretty x = show x ++ "!"

newtype Age = Age Int deriving Pretty via Loud

instance Show Age where
  show (Age n) = "Age " ++ show n

newtype Shout a = Shout a

instance Show a => Show (Shout a) where
  show (Shout a) = "Shout " ++ show a

instance Show a => Pretty (Shout a) where
  pretty (Shout a) = show a ++ "!"

newtype Wrap a = Wrap a deriving Pretty via (Shout a)

instance Show a => Show (Wrap a) where
  show (Wrap a) = "Wrap " ++ show a

newtype Loudly = Loudly Colour

instance Show Loudly where
  show (Loudly c) = "Loudly " ++ show c

instance Pretty Loudly where
  pretty x = show x ++ "!"

data Colour = Red | Green deriving Pretty via Loudly

instance Show Colour where
  show Red = "red"
  show Green = "green"

newtype Down a = Down a

instance Eq a => Eq (Down a) where
  Down a == Down b = a == b

instance Ord a => Ord (Down a) where
  compare (Down a) (Down b) = compare b a

newtype Depth = Depth Int deriving Ord via (Down Int)

instance Eq Depth where
  Depth a == Depth b = a `div` 10 == b `div` 10

same :: Ord a => a -> a -> Bool
same x y = x == y

main :: IO ()
main = do
  putStrLn (both (Age 4))
  putStrLn (both (Wrap 'c'))
  putStrLn (both Green)
  print (compare (Depth 1) (Depth 2), same (Depth 11) (Depth 12))
