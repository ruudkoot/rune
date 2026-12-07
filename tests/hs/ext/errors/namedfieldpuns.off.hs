-- Without NamedFieldPuns a field of a record pattern has its `= pat` (3.17).
-- GHC 9.4.7 refuses it too.
module Main (main) where

data P = P { x :: Int }

f :: P -> Int
f P {x} = x

main :: IO ()
main = print (f (P 1))
