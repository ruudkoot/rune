{-# LANGUAGE Haskell2010 #-}
-- X1's stv.hs: the `a` of `f`'s signature is a variable of its own, not
-- the class's, so `f 3` is at a type of its own, defaulted
module Main where

class C a where
  op :: a -> Int
  op _ = let f :: a -> a
             f z = z
         in f 3

instance C Bool

main :: IO ()
main = print (op True)
