-- GHC's testsuite, typecheck/should_compile/T9569b (rankntypes.T9569b of
-- tests/hs/ext/accept, which is only checked), with a main that uses its
-- values, so that they are compiled and run (the mid-proposals roadmap's
-- M1). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}
module Main (main) where

g :: (Int -> Int) -> Int
g f = f 4

f2 :: (forall a. a -> a) -> Int
f2 f = g f

main :: IO ()
main = print (f2 id)
