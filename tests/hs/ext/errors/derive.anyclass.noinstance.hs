-- DeriveAnyClass: Pretty's superclass Show has no instance at V, so Pretty cannot be derived; GHC 9.4.7 refuses it
-- too ("No instance for (Show V)").
module Main (main) where

class Show a => Pretty a where
  pretty :: a -> String
  pretty = show

data V = V deriving (Pretty)

main :: IO ()
main = putStrLn (pretty V)
