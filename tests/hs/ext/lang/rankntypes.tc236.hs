-- GHC's testsuite, typecheck/should_compile/tc236 (rankntypes.tc236 of
-- tests/hs/ext/accept, which is only checked), with a main that uses its
-- values, so that they are compiled and run (the mid-proposals roadmap's
-- M1). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

module Main (main) where

-- Check that we can have a forall to the right of a double-arrow

f :: forall a. (Num a) => forall b. (Ord b) => a -> b -> b -> a
f x y z = if y>z then x+1 else x

g :: (Num a) => (Ord b) => a -> b -> b -> a
g x y z = if y>z then x+1 else x

main :: IO ()
main = print (f (1 :: Int) 'a' 'b', g (1 :: Int) 'b' 'a')
