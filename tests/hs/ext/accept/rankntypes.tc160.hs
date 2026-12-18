-- GHC's testsuite, typecheck/should_compile/tc160, one of the 31 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC 9.4.7 accepts it.
{-# LANGUAGE RankNTypes #-}

--Tests alpha-renaming in with extended type-synonyms

module ShouldCompile where

type Foo x = forall a. a -> x

foo :: Foo (Foo ())
-- foo :: forall a. a -> forall b. b -> ()
--  NOT   forall a. a -> a -> ()
foo x = undefined

baz = foo 'c' True
