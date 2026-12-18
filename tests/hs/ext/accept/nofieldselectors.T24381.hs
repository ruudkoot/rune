-- GHC's testsuite, overloadedrecflds/should_compile/T24381 (the extension
-- corpus, tests/hs2010/corpus/extcorpus.tsv): under NoFieldSelectors a
-- variable of a field's name, bound by a function's argument, is no
-- shadow of the field, which is no value. GHC 9.4.7 accepts it too.
module M where
data T = C { x :: () }
f x = x
