{-# LANGUAGE OverloadedStrings #-}
-- X1's probe under OverloadedStrings: the literal is of a type of
-- IsString's, and C, which is not standard, leaves it ambiguous (4.3.4), as
-- GHC refuses it (X1-data/probes.tsv)
module Main where
class C a where
  c :: a -> Int
instance C [b] where
  c = length
main :: IO ()
main = print (c "abc")
