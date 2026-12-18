{-# LANGUAGE Haskell2010, NoLambdaCase #-}
-- LambdaCase on by -X, off by the header, the last step.
module Main (main) where

main :: IO ()
main = print ((\case { 0 -> 'z'; _ -> 'o' }) (0 :: Int))
