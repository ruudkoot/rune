-- GHC's testsuite, typecheck/should_compile/tc097 (rankntypes.tc097 of
-- tests/hs/ext/accept, which is only checked), with a main that makes the
-- list monad of halfListMonad and uses its two fields, so that it is
-- compiled and run (the mid-proposals roadmap's M1). GHC 9.4.7 prints the
-- same.
{-# LANGUAGE RankNTypes #-}
-- !!! Local universal quantification.
module Main (main) where

data Monad2 m = MkMonad2 (forall a. a -> m a)
                         (forall a b.  m a -> (a -> m b) -> m b)

halfListMonad  :: (forall a b. [a] -> (a -> [b]) -> [b]) -> Monad2 []
halfListMonad b = MkMonad2 (\x -> [x]) b

main :: IO ()
main =
  case halfListMonad (\xs k -> concatMap k xs) of
    MkMonad2 ret bind -> print (bind (ret 3) (\x -> [x, x + 1 :: Int]), bind "ab" (\c -> [c, c]))
