-- GHC's testsuite, typecheck/should_compile/tc210 (rankntypes.tc210 of
-- tests/hs/ext/accept, which is only checked), with a main that uses its
-- values, so that they are compiled and run (the mid-proposals roadmap's
-- M1). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

module Main (main) where

f :: forall a. a -> forall b. b -> Int
f x = error "urk"

-- Both these should be ok, but an early GHC 6.6 failed

g1 = [ (+) :: Int -> Int -> Int, \x -> f x ]
g2 = [ \x -> f x, (+) :: Int -> Int -> Int ]

main :: IO ()
main = print (head g1 1 2, last g2 3 4, length g1 + length g2)
