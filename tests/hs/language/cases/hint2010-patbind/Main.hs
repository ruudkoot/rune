{-# LANGUAGE Haskell2010 #-}
-- `p :: t <- e` without ScopedTypeVariables, with D11's hint
module Main (main) where

main :: IO ()
main = do
  n :: Int <- return 3
  print n
