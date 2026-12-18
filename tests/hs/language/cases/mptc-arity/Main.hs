{-# LANGUAGE Haskell2010, MultiParamTypeClasses #-}
-- a class of two parameters used at one
module Main (main) where

class Convert a b where
  convert :: a -> b

twice :: Convert a => a -> a
twice x = x

main :: IO ()
main = print (twice True)
