-- GHC's testsuite, typecheck/should_compile/tc148 (rankntypes.tc148 of
-- tests/hs/ext/accept, which is only checked), with an instance at Int and
-- a main that uses combinator, so that it is compiled and run (the
-- mid-proposals roadmap's M1: the method is held lazily in the
-- dictionary, a suspension of a function of a polytype's argument). GHC
-- 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

-- This program tickled a bug in 5.02.2's forall-lifting

module Main (main) where

class Class x where
 combinator' :: (forall y. Class y => y -> y) -> x -> x

combinator :: (forall y. Class y => y -> y)
           -> (forall x. Class x => x -> x)
combinator f = combinator' f

instance Class Int where
  combinator' f x = f x + 1

main :: IO ()
main = print (combinator id (3 :: Int))
