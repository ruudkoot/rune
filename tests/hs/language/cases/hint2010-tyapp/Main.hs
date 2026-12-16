{-# LANGUAGE Haskell2010 #-}
-- a type argument without TypeApplications at the end of a binding's
-- right-hand side, with D11's hint
module Main (main) where

main :: IO ()
main = print $ read @Int "1"
