-- GHC's testsuite, typecheck/should_compile/T4284, one of the 31 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC 9.4.7 accepts it.
{-# LANGUAGE RankNTypes #-}
module Test where

foo :: () -> forall b. b
foo x = undefined

works = id (\x -> foo x)

fails = (id) (\x -> foo x)

-- works type checks, but fails fails with the following error
-- message:
--
--   Cannot match a monotype with `() -> forall b. b'
--   Probable cause: `foo' is applied to too few arguments
--   In the first argument of `(id)', namely `foo'
--   In the expression: (id) foo
