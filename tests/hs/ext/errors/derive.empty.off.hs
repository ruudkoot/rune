-- Without EmptyDataDeriving a deriving clause derives nothing for a type of no constructor; GHC 9.4.7 refuses it too.
-- Pending until rhc reads a data type of no constructor (the haskell2010 roadmap's M7).
module Main (main) where

data Void deriving (Eq)

main :: IO ()
main = print (([] :: [Void]) == [])
