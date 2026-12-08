-- 4.5.1 of Haskell 98: k uses p and the pattern binding uses k, so they are one group, in which p is monomorphic
-- (R21(c)), and its two uses clash
module Main (main) where

p :: a -> a
(p, q) = (\x -> x, fst k)

k = (p 'c', p True)

main :: IO ()
main = print (k, q)
