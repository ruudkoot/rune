{-# LANGUAGE Haskell2010, NoKindSignatures #-}
-- KindSignatures on by -X, off by the header, the last step.
module Main (main) where

newtype Wrap (f :: * -> *) a = Wrap (f a)

main :: IO ()
main = case Wrap (Just 'k') of Wrap m -> print m
