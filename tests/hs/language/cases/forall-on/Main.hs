{-# LANGUAGE Haskell2010, ExplicitForAll #-}
-- X1's forall.hs under ExplicitForAll (M24, D36): `forall` begins a
-- signature's type, and is no type variable
module Main where

idf :: forall -> forall
idf x = x

main :: IO ()
main = print (idf 'c')
