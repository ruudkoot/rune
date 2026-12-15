-- NondecreasingIndentation on (D36's probe, X1's nondecr.hs): a `do` block
-- may open at the column of the block around it, here the alternatives',
-- so `print 1` is its statement, where 9.3 opens it only at a greater
-- column: `do {}` is then empty and the program refused
-- (nondecreasingindentation.off in tests/hs/ext/errors).
-- GHC 9.4.7 prints the same.
module Main (main) where

main :: IO ()
main = case () of
  () -> do
  print 1
