-- NoTraditionalRecordSyntax (X1's notrad.hs, on): a record declaration
-- refused (traditionalrecordsyntax.on in tests/hs/ext/lang is the 2010
-- answer). GHC 9.4.7 refuses it so too.
module Main (main) where

data R = R { a :: Int }

main :: IO ()
main = print (a (R 1))
