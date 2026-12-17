{-# LANGUAGE Haskell2010, ExistentialQuantification #-}
-- X1's forall.hs under ExistentialQuantification (M25), which implies
-- ExplicitForAll: `forall` begins a signature's type, and is no type
-- variable, as under ExplicitForAll (forall-on)
module Main where

idf :: forall -> forall
idf x = x

main :: IO ()
main = print (idf 'c')
