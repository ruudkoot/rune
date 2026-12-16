-- GHC's testsuite, typecheck/should_compile/PushHRIf, one of the 31 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC 9.4.7 accepts it.
{-# LANGUAGE RankNTypes #-}

module PushHRIf where

foo = (if True then id else id) :: forall a. a -> a

bar = (foo 'x', foo True)
