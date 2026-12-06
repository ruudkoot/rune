-- NoTraditionalRecordSyntax: a record construction refused.
-- GHC 9.4.7 refuses it too.
module Main (main) where

data T = T Int deriving Show

main :: IO ()
main = print T {}
