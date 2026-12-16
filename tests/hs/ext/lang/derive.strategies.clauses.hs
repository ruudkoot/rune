-- DerivingStrategies (the haskell2010 roadmap's M21): a data type and a newtype of several deriving clauses, each
-- naming its strategy or none, an empty one among them: stock derives by chapter 11's scheme, anyclass makes an
-- instance of no method of its own (DeriveAnyClass), and a clause of no strategy derives as chapter 11 does; GHC 9.4.7
-- prints the same.
module Main (main) where

class Show a => Pretty a where
  pretty :: a -> String
  pretty x = "<" ++ show x ++ ">"

data Colour = Red | Green | Blue
  deriving ()
  deriving stock (Eq, Ord)
  deriving (Show, Enum, Bounded)
  deriving anyclass Pretty

newtype Age = Age Int
  deriving stock Show
  deriving stock (Eq, Ord)
  deriving anyclass (Pretty)

main :: IO ()
main = do
  print [minBound .. maxBound :: Colour]
  print (Red < Blue, Green == Green)
  putStrLn (pretty Blue)
  print (Age 3 < Age 4)
  putStrLn (pretty (Age 40))
