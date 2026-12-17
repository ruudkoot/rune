{-# LANGUAGE NoMonomorphismRestriction #-}
module Main where
-- lo and hi share their variable: one context, which each has, and each generalised
(lo, hi) = (1, 2) :: Num a => (a, a)
main :: IO ()
main = print (lo :: Int, hi :: Double, lo + hi)
