-- GHC's testsuite, typecheck/should_compile/tc203 (rankntypes.tc203 of
-- tests/hs/ext/accept, which is only checked; its OPTIONS_GHC line left
-- out), with a main that uses its value, unforced, so that it is compiled
-- and run (the mid-proposals roadmap's M1: a polymorphic value that is no
-- function after a context). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

-- Check that we can have a forall after a forall

module Main (main) where

type AnyE a = forall err. Either err a

foo :: Monad m => AnyE (m t)
foo = undefined

main :: IO ()
main = print (length [foo :: Either () (IO ()), foo :: Either () (IO ())])
