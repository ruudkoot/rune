-- GHC's testsuite, typecheck/should_compile/tc140 (rankntypes.tc140 of
-- tests/hs/ext/accept, which is only checked), with a main that makes and
-- takes apart a value of each type, and functions that are the newtypes'
-- constructors themselves, used as values, so that they are compiled and
-- run (the mid-proposals roadmap's M1: an erased newtype's constructor
-- gives its polymorphic field whole). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

-- Make sure for-alls can occur in data types

module Main (main) where

newtype CPS1 a = CPS1 { unCPS1 :: forall ans . (a -> ans) -> ans }

newtype CPS2 a = CPS2 (forall ans . (a -> ans) -> ans)
        -- This one also has an interesting record selector;
        -- caused an applyTypeArgs crash in 5.02.1

data    CPS3 a = CPS3 { unCPS3 :: forall ans . (a -> ans) -> ans }
data    CPS4 a = CPS4 (forall ans . (a -> ans) -> ans)

cps1 :: (forall ans . (Int -> ans) -> ans) -> CPS1 Int
cps1 = CPS1

cps2 :: (forall ans . (a -> ans) -> ans) -> CPS2 a
cps2 = CPS2

main :: IO ()
main = do
  print (unCPS1 (CPS1 (\k -> k 1)) (+ 1) :: Int)
  print (case CPS2 (\k -> k 'a') of CPS2 c -> c succ)
  print (unCPS3 (CPS3 (\k -> k "x")) length)
  print (case CPS4 (\k -> k True) of CPS4 c -> c not)
  print (unCPS1 (cps1 (\k -> k 41)) (+ 1), case cps2 (\k -> k "ab") of CPS2 c -> c reverse)
