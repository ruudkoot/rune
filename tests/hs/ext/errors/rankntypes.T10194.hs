-- GHC's testsuite, typecheck/should_fail/T10194, one of the 17 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC refuses it: "Couldn't match type `b0' with `X'".
{-# LANGUAGE RankNTypes #-}
module T10194 where

type X = forall a . a

comp :: (X -> c) -> (a -> X) -> (a -> c)
comp = (.)
