{-# LANGUAGE NoMonomorphismRestriction #-}
module Main where
import Data.List (genericLength)
-- a signed variable of a pattern binding that is not simple has its signature's type, as an Int,
-- not the default's, and 4.5.5's example at Integer: neither is defaulted
len1, len2 :: Int
(len1, len2) = let l = genericLength "abc" in (l, l + 1)
big, small :: Integer
(big, small) = let l = genericLength [1 .. 1000 :: Int] in (l * 2 ^ 64, l)
main :: IO ()
main = do
  let n, m :: Double
      (n, m) = let k = genericLength "ab" in (k / 4, k)
  print (len1, len2, big, small, n, m)
