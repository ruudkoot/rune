-- GHC's testsuite, typecheck/should_compile/tc097, one of the 31 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC 9.4.7 accepts it.
{-# LANGUAGE RankNTypes #-}
-- !!! Local universal quantification.
module ShouldSucceed where

data Monad2 m = MkMonad2 (forall a. a -> m a)
                         (forall a b.  m a -> (a -> m b) -> m b)

halfListMonad  :: (forall a b. [a] -> (a -> [b]) -> [b]) -> Monad2 []
halfListMonad b = MkMonad2 (\x -> [x]) b
