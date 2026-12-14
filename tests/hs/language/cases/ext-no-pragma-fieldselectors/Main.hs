{-# LANGUAGE Haskell2010, NoFieldSelectors #-}
module Main (main) where

data R = R { a :: Int }

main :: IO ()
main = print (a (R 1))
