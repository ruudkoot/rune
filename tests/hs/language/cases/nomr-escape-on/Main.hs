{-# LANGUAGE NoMonomorphismRestriction #-}
module Main where
-- k generalised, so f's signature holds
k = 1
f :: Num a => a -> a
f x = x + k
main :: IO ()
main = print (f 2 :: Int, f 2.5 :: Double)
