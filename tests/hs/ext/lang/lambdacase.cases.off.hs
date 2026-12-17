-- LambdaCase off (D36's probe, X1's lcases.hs): a lambda whose parameter is
-- named `cases` is valid Haskell 2010 (3.3), which LambdaCase would read as
-- `\cases` (lambdacase.cases.on in tests/hs/ext/errors).
-- GHC 9.4.7 prints the same.
module Main (main) where

f :: Int -> Int
f = \cases -> cases + 1

main :: IO ()
main = print (f 1)
