{-# LANGUAGE Haskell2010, FunctionalDependencies #-}
-- Coll's class used through the store: improvement from its instances
-- and between Main's own uses, its dependency read back
module Main (main) where

import Coll

total :: Stack -> Int
total s = sum (toL (insert 10 s))

main :: IO ()
main = do
  print (toL (pair 1 2 :: Stack))
  print (sizes (pair 'x' 'y' :: String))
  print (total (pair 3 4))
