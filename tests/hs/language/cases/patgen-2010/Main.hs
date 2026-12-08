{-# LANGUAGE Haskell2010 #-}
-- a signature more general than the type its pattern binding gives the variable, refused by the checker (4.4.1)
module Main (main) where

p :: a -> a
(p, q) = (not, 'x')

main :: IO ()
main = print (p True, q)
