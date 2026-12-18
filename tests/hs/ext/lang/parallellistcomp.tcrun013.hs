-- GHC's testsuite, typecheck/should_run/tcrun013 (the extension corpus,
-- tests/hs2010/corpus/extcorpus.tsv): parallel list comprehensions.
-- GHC 9.4.7 prints the same.
module Main where

f xs = [ (x,y) | x <- xs, x>3 | y <- xs ]

main = print (f [0..10])
