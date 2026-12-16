{-# LANGUAGE Haskell2010 #-}
-- a type argument without TypeApplications
module Main (main) where

main :: IO ()
main = print (read @Int "1")
