-- TraditionalRecordSyntax on, as in every edition (X1's notrad.hs): a
-- record declaration and its selector, which NoTraditionalRecordSyntax
-- refuses (notraditionalrecordsyntax.decl in tests/hs/ext/errors).
-- GHC 9.4.7 prints the same.
module Main (main) where

data R = R { a :: Int }

main :: IO ()
main = print (a (R 1))
