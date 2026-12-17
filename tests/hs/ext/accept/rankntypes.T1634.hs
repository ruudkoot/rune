-- GHC's testsuite, typecheck/should_compile/T1634, one of the 31 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC 9.4.7 accepts it.
{-# LANGUAGE RankNTypes #-}

module T1634 where

t1 :: a -> (forall b. b -> (a,b))
t1 x = (,) x
