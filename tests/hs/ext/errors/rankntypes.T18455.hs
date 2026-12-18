-- GHC's testsuite, typecheck/should_fail/T18455, one of the 17 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC refuses it: "SPECIALISE instance type cannot contain nested `forall's or contexts".
{-# LANGUAGE RankNTypes #-}
module T18455 where

class C a

instance C (Either a b) where
  {-# SPECIALISE instance forall a. forall b. C (Either a b) #-}
