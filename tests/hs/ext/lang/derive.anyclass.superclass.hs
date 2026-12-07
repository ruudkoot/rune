-- DeriveAnyClass (the haskell2010 roadmap's M21): `deriving (Show, Pretty)` of a class chapter 11 does not name
-- makes an instance of Pretty with no method of its own, its context what its superclass Show needs at the type
-- (Show a); GHC 9.4.7 prints the same.
module Main (main) where

class Show a => Pretty a where
  pretty :: a -> String
  pretty = show

data T a = T a | U deriving (Show, Pretty)

main :: IO ()
main = putStrLn (pretty (T (1 :: Int))) >> putStrLn (pretty (U :: T Bool))
