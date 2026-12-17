-- GHC's testsuite, typecheck/should_compile/tc160 (rankntypes.tc160 of
-- tests/hs/ext/accept, which is only checked), with a main that uses its
-- values, unforced, so that they are compiled and run (the mid-proposals
-- roadmap's M1). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

--Tests alpha-renaming in with extended type-synonyms

module Main (main) where

type Foo x = forall a. a -> x

foo :: Foo (Foo ())
-- foo :: forall a. a -> forall b. b -> ()
--  NOT   forall a. a -> a -> ()
foo x = undefined

baz = foo 'c' True

main :: IO ()
main = print (length [baz, foo () 'x'])
