-- MultilineStrings off: `"""hi"""` is the strings `""`, `"hi"` and `""`
-- (2.6), the first applied to the others, and a string is no function.
-- GHC 9.4.7 refuses it too.
module Main (main) where

main :: IO ()
main = putStrLn """hi"""
