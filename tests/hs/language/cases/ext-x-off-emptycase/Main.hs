-- EmptyCase on, then off, by -X: the last step wins.
module Main (main) where

f :: Bool -> Int
f b = case b of {}

main :: IO ()
main = print (length [f True])
