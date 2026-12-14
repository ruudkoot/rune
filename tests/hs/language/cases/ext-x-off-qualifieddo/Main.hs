-- QualifiedDo on, then off, by -X: the last step wins, and `Just.do id` is
-- `Just . do id` (2.4).
module Main (main) where

f :: Int -> Maybe Int
f = Just.do id

main :: IO ()
main = print (f 1)
