-- GHC's testsuite, rename/should_compile/rn065 (trac #1491; the extension
-- corpus, tests/hs2010/corpus/extcorpus.tsv), with its Rn065A: `T{..}` of
-- a record of another module binds its field `a`. GHC 9.4.7 accepts it
-- too.
module Foo where

import Rn065A

f T{..} = a + 1
