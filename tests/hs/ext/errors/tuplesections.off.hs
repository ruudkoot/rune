-- Without TupleSections a tuple has every component (3.8).
-- GHC 9.4.7 refuses it too.
module Main (main) where

main :: IO ()
main = print (map (, True) "ab")
