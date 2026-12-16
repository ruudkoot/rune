-- DerivingStrategies: the stock strategy derives chapter 11's classes alone, even under DeriveAnyClass; GHC 9.4.7
-- refuses it too.
module Main (main) where

class Pretty a where
  pretty :: a -> String
  pretty _ = "?"

data Colour = Red | Green deriving stock (Pretty)

main :: IO ()
main = putStrLn (pretty Red)
