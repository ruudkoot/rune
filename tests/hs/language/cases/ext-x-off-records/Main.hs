-- RecordWildCards and DuplicateRecordFields on, then off, by -X: the last
-- step wins, and DisambiguateRecordFields, which each implied, stays on.
module Main (main) where

data P = P { x :: Int }
data Q = Q { x :: Int }

main :: IO ()
main = print (case P 1 of P {x = n} -> n)
