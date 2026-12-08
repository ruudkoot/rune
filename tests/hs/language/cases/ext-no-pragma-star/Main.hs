{-# LANGUAGE Haskell2010, KindSignatures, NoStarIsType #-}
-- NoStarIsType by pragma: `*` is no kind then.
module Main (main) where

newtype Wrap (f :: * -> *) a = Wrap (f a)

main :: IO ()
main = case Wrap (Just 'k') of Wrap m -> print m
