-- rows: R39 N18
-- Report 6.3.4 and the erratum of May 2003 (readings.md R39): the enumFrom family at Float and Double is strict, so
-- [undefined ..] is bottom as soon as its spine is.
-- Haskell 2010's copy of tests/hs/lang/std.enum.strict.float_seq, pinning reading N18 (98's erratum read onto 2010's
-- unchanged text, tests/hs2010/readings.md), which the 98 program, unshared here, cannot pin.
module Main (main) where

main :: IO ()
main = do
  putStrLn "probe"
  print (length (take 2 ([undefined ..] :: [Double])))
