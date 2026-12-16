-- GHC's testsuite, typecheck/should_compile/tc206 (rankntypes.tc206 of
-- tests/hs/ext/accept, which is only checked; its OPTIONS_GHC line left
-- out), with an instance at () and a main that uses its values, unforced,
-- so that they are compiled and run (the mid-proposals roadmap's M1). GHC
-- 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

-- This one showed up a bug in pre-subsumption

module Main (main) where

class Data a where {}

type GenericQ r = forall a. Data a => a -> r

everything :: (r -> r -> r) -> GenericQ r 
everything k f  = error "urk"


-- | Get a list of all entities that meet a predicate
listify :: (r -> Bool) -> GenericQ [r]
listify p = everything (++) 

instance Data ()

main :: IO ()
main = print (length [listify (const True) () :: [Int], everything (++) () :: [Int]])
