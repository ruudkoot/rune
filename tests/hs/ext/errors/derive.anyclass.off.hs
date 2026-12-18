-- Without DeriveAnyClass a class chapter 11 does not name cannot be derived (11).
module Main (main) where

class Show a => Pretty a where
  pretty :: a -> String
  pretty = show

data T a = T a | U deriving (Show, Pretty)

main :: IO ()
main = putStrLn (pretty (U :: T Bool))
