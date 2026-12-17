-- Without TupleSections a tuple has every component (3.8): no last one
-- missing either.
-- GHC 9.4.7 refuses it too.
module Main (main) where

main :: IO ()
main = print (map ('a',) [True])
