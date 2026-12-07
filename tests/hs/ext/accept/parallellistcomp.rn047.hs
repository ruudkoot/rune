-- GHC's testsuite, rename/should_compile/rn047 (the extension corpus,
-- tests/hs2010/corpus/extcorpus.tsv): a branch's `let` binds a variable the
-- head uses. GHC 9.4.7 accepts it too.
module ShouldCompile where

t :: [Int]
t = [ q | y <- [1..10]
        | z <- [30..40], let q = z*z]
