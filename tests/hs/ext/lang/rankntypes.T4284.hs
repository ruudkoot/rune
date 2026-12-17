-- GHC's testsuite, typecheck/should_compile/T4284 (rankntypes.T4284 of
-- tests/hs/ext/accept, which is only checked), with a main that uses each
-- of its values, unforced, so that they are compiled and run (the
-- mid-proposals roadmap's M1: foo's result is a polymorphic value that is
-- no function). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}
module Main (main) where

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

main :: IO ()
main = print (length [works () :: Int, fails () :: Int, foo () :: Int])
