{-# LANGUAGE Haskell2010, FunctionalDependencies, FlexibleContexts #-}
-- E12's given-improvement.hs, Karachalias and Schrijvers 2017's example:
-- the dependency would equate the signature's `b` with Bool, an equality
-- System F cannot carry, refused as GHC refuses it (D34)
module Main (main) where

class C a b | a -> b

instance C Int Bool

f :: C Int b => b -> Bool
f x = x

main :: IO ()
main = print (f True)
