{-# LANGUAGE Haskell2010, NoQualifiedDo #-}
-- QualifiedDo on by -X, off by the header, the last step: `Just.do id` is
-- `Just . do id` (2.4), as X1's qualdo probe has it off.
module Main (main) where

f :: Int -> Maybe Int
f = Just.do id

main :: IO ()
main = print (f 1)
