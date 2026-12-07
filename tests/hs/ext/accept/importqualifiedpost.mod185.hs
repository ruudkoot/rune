-- GHC's testsuite, module/mod185 (the extension corpus,
-- tests/hs2010/corpus/extcorpus.tsv): with ImportQualifiedPost, the Prelude
-- imported qualified only, after the module's name. GHC 9.4.7 accepts it too.
import Prelude qualified

main = Prelude.undefined
