-- a pattern's signature in a module of 98, with D11's hint
module Main (main) where

main :: IO ()
main = print ((\(x :: Int) -> x + 1) 2)
