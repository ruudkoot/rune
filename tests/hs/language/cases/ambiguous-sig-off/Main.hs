{-# LANGUAGE Haskell2010 #-}
-- a signature whose context names a variable its type does not (4.3.4),
-- refused without AllowAmbiguousTypes, with D11's hint
module Main (main) where

size :: Show a => Int
size = 3

main :: IO ()
main = print (3 :: Int)
