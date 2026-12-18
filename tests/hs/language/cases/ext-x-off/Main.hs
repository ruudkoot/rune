-- LambdaCase on, then off, by -X: the last step wins.
module Main (main) where

main :: IO ()
main = print ((\case { 0 -> 'z'; _ -> 'o' }) (0 :: Int))
