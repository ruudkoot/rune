-- GHC's testsuite, typecheck/should_compile/tc233, one of the 31 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC 9.4.7 accepts it.

{-# LANGUAGE RankNTypes #-}

module ShouldCompile where

newtype Swizzle = MkSwizzle (forall a. Ord a => [a] -> [a])

