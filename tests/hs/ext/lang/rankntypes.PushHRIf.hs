-- GHC's testsuite, typecheck/should_compile/PushHRIf (rankntypes.PushHRIf
-- of tests/hs/ext/accept, which is only checked), with a main that uses
-- its values, so that they are compiled and run (the mid-proposals
-- roadmap's M1). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

module Main (main) where

foo = (if True then id else id) :: forall a. a -> a

bar = (foo 'x', foo True)

main :: IO ()
main = do
  print bar
  print (foo (3 :: Int))
