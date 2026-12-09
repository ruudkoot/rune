{-# LANGUAGE Haskell2010, NoDuplicateRecordFields #-}
-- DuplicateRecordFields on by -X, off by the header, the last step.
module Main (main) where

data P = P { x :: Int }
data Q = Q { x :: Int }

main :: IO ()
main = print (case P 1 of P {x = n} -> n)
