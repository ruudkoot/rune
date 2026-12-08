{-# LANGUAGE Haskell2010, KindSignatures #-}
-- KindSignatures on by the header of a module of Haskell 2010.
module Main (main) where

newtype Wrap (f :: * -> *) a = Wrap (f a)

main :: IO ()
main = case Wrap (Just 'k') of Wrap m -> print m
