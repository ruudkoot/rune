-- GHC's testsuite, typecheck/should_compile/T1634 (rankntypes.T1634 of
-- tests/hs/ext/accept, which is only checked), with a main that uses its
-- value, so that it is compiled and run (the mid-proposals roadmap's M1).
-- GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

module Main (main) where

t1 :: a -> (forall b. b -> (a,b))
t1 x = (,) x

main :: IO ()
main = print (t1 'x' True, t1 (1 :: Int) "s")
