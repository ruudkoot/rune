-- NoTraditionalRecordSyntax: a record pattern refused, though the type is
-- not declared with records.
-- GHC 9.4.7 refuses it too.
module Main (main) where

data T = T Int

f :: T -> Int
f T {} = 0

main :: IO ()
main = print (f (T 1))
