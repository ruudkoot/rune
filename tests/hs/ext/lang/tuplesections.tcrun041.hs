-- GHC's testsuite, typecheck/should_run/tcrun041 (the extension corpus,
-- tests/hs2010/corpus/extcorpus.tsv): tuple sections of two and three
-- components, one missing, the first or the last, and two missing; its
-- unboxed tuples (UnboxedTuples) left out. GHC 9.4.7 prints the same.
module Main where

a :: Int -> (Int, Bool)
a = ( , True)

b :: Bool -> (Int, Bool)
b = (1, )

c :: a -> (a, Bool)
c = (, True || False)

d = (,1,)

main = print (a 1, b False, c "Hello", c 1337, d "Yeah" "Baby")
