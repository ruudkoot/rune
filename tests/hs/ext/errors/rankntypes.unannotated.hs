-- A lambda's variable has a monotype unless the type the lambda is
-- checked against gives it a polytype: with no annotation, `f` is used at
-- one type, and `f 1` and `f True` disagree. GHC 9.4.7 refuses it too.
module Main (main) where

main :: IO ()
main = print ((\f -> (f (1 :: Int), f True)) id)
