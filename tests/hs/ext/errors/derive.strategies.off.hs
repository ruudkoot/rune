-- Without DerivingStrategies a deriving clause names no strategy: `stock` is a type class's name here (4.2.1).
module Main (main) where

data Colour = Red | Green deriving stock (Eq)

main :: IO ()
main = print (Red == Green)
