-- GHC's testsuite, typecheck/should_compile/T18412, one of the 31 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC 9.4.7 accepts it.
{-# LANGUAGE RankNTypes #-}

module T18412 where

hr :: (forall a. a -> a) -> ()
hr _ = ()

foo x = case x of () -> hr

-- This did not use to be allowed, because the
-- multiple branches have (the same) polytypes
-- Enhancement July 2020
bar x = case x of True -> hr
                  False -> hr
