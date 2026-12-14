-- rows: R30 N18
-- Report 5.2: subordinate method names are unqualified (and 10.5 by 98's erratum Sept 2004): not C(N.m) (R30).
-- Haskell 2010's copy of tests/hs/errors/mod.exp.class.sub.unqualified, pinning reading N18 (98's erratum read onto
-- 2010's unchanged text, tests/hs2010/readings.md), which the 98 program, unshared here, cannot pin.
module Main (main, C(Main.m)) where

class C a where
  m :: a -> Int

main :: IO ()
main = return ()
