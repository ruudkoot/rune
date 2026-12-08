-- DefaultSignatures with DeriveAnyClass: a derived instance takes every default, and its context is what the
-- superclasses and the default signatures' contexts need at the type, as GHC infers it. GHC 9.4.7 prints the same.
module Main (main) where

class Pretty a where
  pretty :: a -> String
  default pretty :: Show a => a -> String
  pretty x = "pretty " ++ show x

data Colour = Red | Green deriving (Show, Pretty)

data Box a = Box a deriving (Show, Pretty)

main :: IO ()
main = do
  putStrLn (pretty Green)
  putStrLn (pretty (Box 'q'))
