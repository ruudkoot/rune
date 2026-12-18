-- 4.5.1 of Haskell 98: p is monomorphic in its own group (R21(c)), so its two uses in its own binding clash
module Main (main) where

p :: a -> a
(p, q) = (\x -> x, (p 'c', p True))

main :: IO ()
main = print (p "s", q)
