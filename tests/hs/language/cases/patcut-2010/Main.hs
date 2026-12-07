{-# LANGUAGE Haskell2010 #-}
-- 4.5.1 of Haskell 2010: a use of p, a signed variable of a pattern binding that is not simple, makes no dependency,
-- so k is a group of its own and uses p at its signature twice (the haskell2010 roadmap's D16, (i))
module Main (main) where

p :: a -> a
(p, q) = (\x -> x, fst k)

k = (p 'c', p True)

main :: IO ()
main = print (k, q)
