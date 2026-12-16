{-# LANGUAGE NoMonomorphismRestriction #-}
module Main where
-- GHC gives a and b each its own context; rhc's group has one (R21), so Num of a's
-- variable, which b's type lacks, is defaulted for the group, and a is an Integer
(a, b) = (1, 2)
main :: IO ()
main = print (a :: Int, a :: Double, b :: Integer, b :: Double)
