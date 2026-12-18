-- GHC's testsuite, parser/should_compile/read050, as jhc's regression tests
-- keep it (the extension corpus, tests/hs2010/corpus/extcorpus.tsv): with
-- KindSignatures, a parameter of a data type given its kind `*`. GHC 9.4.7
-- accepts it too.
module Foo where

data Foo (a :: *) = Foo a
