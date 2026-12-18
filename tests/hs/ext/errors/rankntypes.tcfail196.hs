-- GHC's testsuite, typecheck/should_fail/tcfail196, one of the 17 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC refuses it: "Illegal polymorphic type: forall a. a".
{-# LANGUAGE RankNTypes #-}

module ShouldFail where

bar :: Num (forall a. a) => Int -> Int
bar = error "urk"

