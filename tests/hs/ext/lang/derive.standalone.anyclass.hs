-- StandaloneDeriving with DerivingStrategies and DeriveAnyClass (the haskell2010 roadmap's M21): a deriving
-- declaration of the anyclass strategy makes an instance of no method of its own at any type, a library's among them,
-- with the context written; one of the stock strategy, chapter 11's; DeriveFunctor's Functor by a declaration too;
-- GHC 9.4.7 prints the same.
module Main (main) where

class Show a => Pretty a where
  pretty :: a -> String
  pretty x = "<" ++ show x ++ ">"

data T a = T a [a]
data Box a = Box a (Maybe a)

deriving anyclass instance Pretty Bool
deriving anyclass instance Show a => Pretty (Maybe a)
deriving stock instance Show a => Show (T a)
deriving anyclass instance Show a => Pretty (T a)
deriving instance Show a => Show (Box a)
deriving instance Functor Box

main :: IO ()
main = do
  putStrLn (pretty True)
  putStrLn (pretty (Just 'x'))
  putStrLn (pretty (T 1 [2, 3 :: Int]))
  print (fmap (+ 1) (Box 1 (Just (2 :: Int))))
