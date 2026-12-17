-- GHC's testsuite, typecheck/should_compile/tc158 (rankntypes.tc158 of
-- tests/hs/ext/accept, which is only checked), with a main that uses its
-- value, unforced, so that it is compiled and run (the mid-proposals
-- roadmap's M1: a lazy argument of a function of a polytype's argument).
-- GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

-- Types should be checked for well-formedness only after
-- expanding type synonyms.  GHC 5.03 fails this

module Main (main) where

type All u = forall x. x->u
type All' u = u -> All u

all1 :: All u -> (u -> All u) -> All u
all1 _ _ = undefined

main :: IO ()
main = print (length [all1 (const 'a') (\c -> const c) ()])
