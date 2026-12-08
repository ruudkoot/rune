{-# LANGUAGE Haskell2010 #-}
-- a class of two parameters, without MultiParamTypeClasses
module Main (main) where

class Convert a b where
  convert :: a -> b

instance Convert Int Bool where
  convert n = n /= 0

main :: IO ()
main = print (convert (3 :: Int) :: Bool)
