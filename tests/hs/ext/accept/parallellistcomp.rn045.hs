-- GHC's testsuite, rename/should_compile/rn045 (the extension corpus,
-- tests/hs2010/corpus/extcorpus.tsv): each branch's variable used in the
-- head. GHC 9.4.7 accepts it too.
module ShouldCompile where

t :: [(Char,Char)]
t = [ (a,b) | a <- "foo" | b <- "bar" ]
