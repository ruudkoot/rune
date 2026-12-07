-- NoTraditionalRecordSyntax, then TraditionalRecordSyntax again, by -X.
module Main (main) where

data R = R { a :: Int }

main :: IO ()
main = print (a (R 1))
