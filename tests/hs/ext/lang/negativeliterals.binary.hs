-- NegativeLiterals: GHC's testsuite, parser/should_run/BinaryLiterals0, an
-- anti-test of BinaryLiterals (GHC's #9224; E8's corpus, extcorpus.tsv's
-- row of NegativeLiterals): without BinaryLiterals `0b10` is `0` applied to
-- `b10`, and `-0b10` the negative literal `-0`, a negation of 0, applied
-- to it, each pair's first component 0.
-- GHC 9.4.7 prints the same.
module Main (main) where

main :: IO ()
main = print lst
  where
    -- "0b0" is to be parsed as "0 b0"
    lst = [ (,) 0b0, (,) 0b1, (,) 0b10, (,) 0b11
          , (,) -0b0, (,) -0b1, (,) -0b10, (,) -0b11
          ] :: [(Int,Int)]
    b0 = 60
    b1 = 61
    b11 = 611
    b10 = 610
