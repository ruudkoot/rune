{-# LANGUAGE Haskell2010 #-}
-- 4.5.1 of Haskell 2010: the binding's own use of p, which has a signature, makes no dependency either, so p has its
-- signature there and is used at two types (D16, (i))
module Main (main) where

p :: a -> a
(p, q) = (\x -> x, (p 'c', p True))

main :: IO ()
main = print (p "s", q)
