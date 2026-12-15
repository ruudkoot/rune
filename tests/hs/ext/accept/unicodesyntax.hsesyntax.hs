-- haskell-src-exts's tests/examples/UnicodeSyntax.hs (the extension corpus,
-- tests/hs2010/corpus/extcorpus.tsv), with the UnicodeSyntax and
-- ExplicitForAll it names: `∷`, `→`, `←` and `∀`; the Report's `System` for
-- its `System.Environment`. GHC 9.4.7 accepts it too, with
-- `System.Environment`; errors/unicodesyntax.hse refuses it without
-- ExplicitForAll.
module UnicodeSyntax where

import System (getArgs)

main ∷ IO ()
main = do
  as ← getArgs
  print $ test 0

test ∷ Int → Bool
test x = x*5 == x+8

id1 ∷ ∀ a . a → a
id1 x = x
