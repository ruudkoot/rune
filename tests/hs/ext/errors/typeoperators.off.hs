-- TypeOperators off: a name in backquotes between types is an operator of
-- types, refused with D11's hint. GHC 9.4.7 refuses it too, naming
-- TypeOperators.
module Main (main) where

pair :: Int `Either` Bool
pair = Left 1

main :: IO ()
main = print pair
