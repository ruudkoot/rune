-- GHC's testsuite, typecheck/should_compile/tc157 (rankntypes.tc157 of
-- tests/hs/ext/accept, which is only checked), with a main that uses each
-- of its values, unforced, so that they are compiled and run (the
-- mid-proposals roadmap's M1). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

-- Test silly type synonyms

module Main (main) where

type C u a = u  -- Note 'a' unused

foo :: (forall a. C u a -> C u a) -> u
foo x = undefined x

bar :: Num u => u
bar = foo (\t -> t + t)
-- The (Num u) should not get trapped inside the
-- /\a-abstraction which the compiler constructs for
-- the arg to foo.  But it might because it's Num (C u a)!

-- This test tickles a bizarre corner case documented
-- as [Silly Type Synonym] in GHC.Tc.Utils.TcMType

main :: IO ()
main = print (length [bar :: Int, foo id :: Int])
