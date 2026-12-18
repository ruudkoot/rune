-- GHC's testsuite, typecheck/should_compile/T10390 (rankntypes.T10390 of
-- tests/hs/ext/accept, which is only checked), with an instance at Int and
-- a main that uses the class's method at a pair, so that it is compiled and
-- run (the mid-proposals roadmap's M1: the method's argument is held
-- lazily in the dictionary, a suspension of a function of a polytype's
-- argument). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

module Main (main) where

class ApPair r where
  apPair :: (forall a . (ApPair a, Num a) => Maybe a) -> Maybe r

instance (ApPair a, ApPair b) => ApPair (a,b) where
  apPair x = apPair' x

apPair' :: (ApPair b, ApPair c)
        => (forall a . (Num a, ApPair a) => Maybe a) -> Maybe (b,c)
            -- NB constraints in a different order to apPair
apPair' f =  let (Just a) = apPair f
                 (Just b) = apPair f
          in Just $ (a, b)

instance ApPair Int where
  apPair x = x

main :: IO ()
main = do
  print (apPair (Just 3) :: Maybe (Int, Int))
  print (apPair (Just 4) :: Maybe (Int, (Int, Int)))
