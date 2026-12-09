-- rows: R72 N18
-- Report 2010 10.5, with 98's erratum Sept 2004: export -> qtycls [(..) | ( var1 , ... , varn )]: a class's methods are
-- named unqualified in an export.
-- Haskell 2010's copy of tests/hs/errors/syn.r.export.classqvar, pinning reading N18 (98's erratum read onto 2010's
-- unchanged text, tests/hs2010/readings.md), which the 98 program, unshared here, cannot pin.
module Main (main, Eq((Prelude.==))) where

main :: IO ()
main = return ()
