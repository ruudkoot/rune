-- GHC's testsuite, typecheck/should_compile/T18412 (rankntypes.T18412 of
-- tests/hs/ext/accept, which is only checked), with a main that uses each
-- of its values, so that they are compiled and run (the mid-proposals
-- roadmap's M1). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

module Main (main) where

hr :: (forall a. a -> a) -> ()
hr _ = ()

foo x = case x of () -> hr

-- This did not use to be allowed, because the
-- multiple branches have (the same) polytypes
-- Enhancement July 2020
bar x = case x of True -> hr
                  False -> hr

main :: IO ()
main = print (foo () id, bar True id, bar False id)
