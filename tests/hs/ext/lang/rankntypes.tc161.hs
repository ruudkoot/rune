-- GHC's testsuite, typecheck/should_compile/tc161 (rankntypes.tc161 of
-- tests/hs/ext/accept, which is only checked), with a main that uses the
-- method the instance leaves out, unforced, so that it is compiled and run
-- (the mid-proposals roadmap's M1: the method is rhc's error at its own
-- type, a forall given where a type variable stands). GHC 9.4.7 prints the
-- same.
{-# LANGUAGE RankNTypes #-}
-- Blew up GHC 5.04, with:
--    Ambiguous type variable(s) `q' in the constraint `Foo q'
--    arising from a function with an overloaded argument type at Foo.hs:7
--      Expected type: Int -> (forall q1. (Foo q1) => q1 -> a) -> a
--      Inferred type: Int -> (q -> a) -> a
--    In the application `GHC.Err.noMethodBindingError "Foo.hs:7|Foo.foo"#'
--
-- Fix is to give wild-card args to the default methods
-- See GHC.Tc.TyCl.Class.mkDefMethRhs

module Main (main) where

class Foo a where
  op :: Eq c => c -> (forall b. Eq b => b->b) -> a -> a

instance Foo Int

main :: IO ()
main = print (length [op 'c' id (3 :: Int)])
