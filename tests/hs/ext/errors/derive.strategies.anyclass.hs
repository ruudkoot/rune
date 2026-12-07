-- DerivingStrategies: the anyclass strategy derives under DeriveAnyClass alone; GHC 9.4.7 refuses it too.
module Main (main) where

class Pretty a where
  pretty :: a -> String
  pretty _ = "?"

data Colour = Red | Green deriving anyclass (Pretty)

main :: IO ()
main = putStrLn (pretty Red)
