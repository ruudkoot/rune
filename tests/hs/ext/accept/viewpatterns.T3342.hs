-- GHC's testsuite, typecheck/should_compile/T3342 (the extension corpus,
-- tests/hs2010/corpus/extcorpus.tsv): a view pattern beside an
-- as-pattern, in a function with no signature. GHC 9.4.7 accepts it too.
module T3342 where

data F = FT String [F]
data G = GX F F | GY

spec :: F -> G
spec (FT "X"  [t1, t2]) = GX t1 t2
spec _                  = GY

-- walk :: F -> F
walk (spec -> GX _ t2) = walk t2
walk t@(FT _ _)        = t
