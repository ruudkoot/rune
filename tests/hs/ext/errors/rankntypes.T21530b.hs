-- GHC's testsuite, typecheck/should_fail/T21530b, one of the 17 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC refuses it: "Couldn't match type: forall a. (Show a, Eq a) => a -> String".
{-# LANGUAGE RankNTypes #-}

module T21530b where

f :: (forall a. (Show a, Eq a) => a -> String) -> String
f h = h True

g :: (forall a. Show a => a -> String) -> String
g = f
