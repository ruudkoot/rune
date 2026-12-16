-- Without BlockArguments a lambda is an argument only in parentheses.
-- GHC 9.4.7 refuses it too.
module Main (main) where

main :: IO ()
main = print (map \x -> x + 1 $ [1, 2 :: Int])
