-- haskell-src-exts's tests/examples/ImportQualifiedPost.hs (the extension
-- corpus, tests/hs2010/corpus/extcorpus.tsv): `qualified` after the module's
-- name and before `as`; the Report's `List` for its `Data.List`, and a use of
-- the alias. GHC 9.4.7 accepts it too, with `Data.List`.
module ImportQualifiedPost where

import List qualified as L

sorted :: [Int] -> [Int]
sorted = L.sort
