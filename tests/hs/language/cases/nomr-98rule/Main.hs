{-# LANGUAGE NoMonomorphismRestriction #-}
module Main where
-- X2's example: without the restriction big is generalised, an Integer where defaulted
big = 2^64
f :: Int -> Int
f x = x
main :: IO ()
main = print (f big, big)
