-- Without ViewPatterns a pattern in parentheses cannot go on with `->`
-- (3.17.1's apat).
-- GHC 9.4.7 refuses it too: "Illegal view pattern", suggesting ViewPatterns.
module Main (main) where

f :: Int -> Int
f (negate -> x) = x

main :: IO ()
main = print (f 1)
