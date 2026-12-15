-- TypeOperators off: a declaration of a type operator, `data a :+: b`, is
-- refused with D11's hint. GHC 9.4.7 refuses it too, naming TypeOperators.
module Main (main) where

data a :+: b = L a | R b

main :: IO ()
main = return ()
