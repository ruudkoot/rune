-- GHC's testsuite, parser/should_compile/read055 (the extension corpus,
-- tests/hs2010/corpus/extcorpus.tsv): a parallel comprehension whose branches
-- each draw from the list being defined. GHC 9.4.7 accepts it too.
module Foo where

foo = [ ()
      | () <- foo
      | () <- foo
      ]
