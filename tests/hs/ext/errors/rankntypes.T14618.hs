-- GHC's testsuite, typecheck/should_fail/T14618, one of the 17 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC refuses it: "Couldn't match expected type `b' with actual type `a'".
{-# LANGUAGE Haskell2010 #-}
{-# LANGUAGE RankNTypes #-}

module T14618 where

safeCoerce :: a -> b
safeCoerce = f'
    where
        f :: d -> forall c. d
        f x = x

        f' = f
