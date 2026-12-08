{-# LANGUAGE Haskell2010, NoRelaxedPolyRec #-}
-- C8 (the haskell2010 roadmap's D7, (i)): NoRelaxedPolyRec in a module of Haskell 2010 is inert, with a warning, so
-- the module keeps 2010's dependency analysis: 4.5.1's example, and a signed variable of a pattern binding
module Main (main) where

f :: Eq a => a -> Bool
f x = x == x || g True

g :: Ord a => a -> Bool
g y = y < y || f y

p :: a -> a
(p, q) = (\x -> x, fst k)

k = (p 'c', p True)

main :: IO ()
main = print (f 'c', g (1 :: Int), k, q)
