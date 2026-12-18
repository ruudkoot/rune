{-# LANGUAGE LambdaCase #-}
-- A module of Haskell 98 reads no name of its header but an edition's (D6):
-- LambdaCase is not on here.
module Main (main) where

main :: IO ()
main = print ((\case { 0 -> 'z'; _ -> 'o' }) (0 :: Int))
