-- EmptyDataDeriving (the haskell2010 roadmap's M21): a deriving clause derives Eq, Ord, Show and Read for a type of
-- no constructor, by GHC's methods (any two values equal, none read, Show forcing its value), Functor by
-- DeriveFunctor's, and a deriving declaration derives for one without it; GHC 9.4.7 prints the same. Pending until
-- rhc reads a data type of no constructor (the roadmap's M7).
module Main (main) where

data Void deriving (Eq, Ord, Show, Read)
data V a deriving (Functor)
data W
deriving instance Eq W
deriving instance Show W

main :: IO ()
main = do
  print ((read "[]" :: [Void]), (reads "x" :: [(Void, String)]))
  print (([] :: [Void]) == [])
  print (fmap id ([] :: [V Int]) `seq` ())
  print (compare (undefined :: Void) undefined)
  print ((undefined :: Void) == undefined)
  print ([] :: [W])
