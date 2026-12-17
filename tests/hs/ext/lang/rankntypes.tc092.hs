-- GHC's testsuite, typecheck/should_compile/tc092 (rankntypes.tc092 of
-- tests/hs/ext/accept, which is only checked; its OPTIONS_GHC line left
-- out), with a main that takes each of its values apart, so that they are
-- compiled and run (the mid-proposals roadmap's M1). GHC 9.4.7 prints the
-- same.
{-# LANGUAGE RankNTypes #-}

module Main (main) where

data Empty q                    =  Empty (forall a. Ord a => q a)
q                               :: (Ord a) => [a]
q                               =  []
e0, e1, e2                      :: Empty []
e0                              =  Empty []
e1                              =  Empty ([] :: (Ord a) => [a])
e2                              =  Empty q

size :: Empty [] -> Int
size (Empty xs) = length (xs :: [Int])

main :: IO ()
main = print (map size [e0, e1, e2])
