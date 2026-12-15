-- GHC's testsuite, typecheck/should_fail/T11514, one of the 17 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC refuses it: "Couldn't match expected type `(Show a => a -> a) -> ()'".
{-# LANGUAGE RankNTypes #-}

module T11514 where

foo :: forall a. (Show a => a -> a) -> ()
foo = undefined
