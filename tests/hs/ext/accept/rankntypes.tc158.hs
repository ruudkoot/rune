-- GHC's testsuite, typecheck/should_compile/tc158, one of the 31 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC 9.4.7 accepts it.
{-# LANGUAGE RankNTypes #-}

-- Types should be checked for well-formedness only after
-- expanding type synonyms.  GHC 5.03 fails this

module ShouldCompile where

type All u = forall x. x->u
type All' u = u -> All u

all1 :: All u -> (u -> All u) -> All u
all1 _ _ = undefined
