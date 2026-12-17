-- GHC's testsuite, typecheck/should_fail/T18127a, one of the 17 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC refuses it: "Couldn't match expected type `(forall a. a) -> ()'".
{-# LANGUAGE RankNTypes #-}
module T18127a where

a :: (forall a. a) -> ()
a = undefined

b :: (Show a => a) -> ()
b = undefined

type C = forall a. a
c :: C -> ()
c = undefined

type D a = Show a => a
d :: D a -> ()
d = undefined
