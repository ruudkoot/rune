-- In Haskell 98 `foreign` is an ordinary variable (2.4); Haskell 2010 reserves it (8.3)
module Main where

foreign :: Int -> Int
foreign x = x + 1

main :: IO ()
main = print (foreign 41)
