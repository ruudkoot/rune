-- GHC's testsuite, typecheck/should_compile/tc190, as jhc's regression tests
-- keep it (tests/hs2010/corpus/filtered.tsv sets it aside for the CPP its
-- pragma asks for, which it does not need; GHC's own copy names
-- KindSignatures too): a parameter of kind * -> * that no field uses, and a
-- record update at it, which GHC 6.2 refused. GHC 9.4.7 accepts it.
module Foo where

data HT (ref :: * -> *)
  = HT { kcount :: Int }

set_kcount :: Int -> HT s -> HT s
set_kcount kc ht = ht{kcount=kc}
