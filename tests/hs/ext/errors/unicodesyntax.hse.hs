-- haskell-src-exts's tests/examples/UnicodeSyntax.hs (the extension corpus,
-- tests/hs2010/corpus/extcorpus.tsv), without the ExplicitForAll it names:
-- `∀` is ExplicitForAll's `forall`, so rhc refuses it, as GHC 9.4.7 does;
-- accept/unicodesyntax.hsesyntax has it with ExplicitForAll. The Report's
-- `System` for its `System.Environment`.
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
