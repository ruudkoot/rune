-- Without NamedFieldPuns a field of a construction has its `= exp` (3.15.2).
-- GHC 9.4.7 refuses it too.
module Main (main) where

data P = P { x :: Int } deriving Show

main :: IO ()
main = let x = 1 in print P {x}
