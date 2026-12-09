{-# LANGUAGE Haskell2010 #-}
-- X1's forall.hs: in the Report, `forall` is an ordinary name, of a type
-- variable too, where GHC reserves it in every mode
module Main where

idf :: forall -> forall
idf x = x

main :: IO ()
main = print (idf 'c')
