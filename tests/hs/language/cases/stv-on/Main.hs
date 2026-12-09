{-# LANGUAGE Haskell2010, ScopedTypeVariables #-}
-- X1's stv.hs under ScopedTypeVariables (M24): the class's `a` stands over
-- its default, so `f 3` is at the class's type, which `Num` is not given
module Main where

class C a where
  op :: a -> Int
  op _ = let f :: a -> a
             f z = z
         in f 3

instance C Bool

main :: IO ()
main = print (op True)
