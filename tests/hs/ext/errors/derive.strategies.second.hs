-- Without DerivingStrategies a data declaration has one deriving clause (4.2.1).
module Main (main) where

data Colour = Red | Green deriving (Eq) deriving (Show)

main :: IO ()
main = print (Red == Green)
