-- GHC's testsuite, module/mod181 (the extension corpus,
-- tests/hs2010/corpus/extcorpus.tsv): with ImportQualifiedPost, `qualified`
-- after the module's name; the Prelude imported qualified only. Its `main`
-- is `Prelude.undefined` there, a value here.
-- GHC 9.4.7 prints the same.
import Prelude qualified

main = Prelude.print (Prelude.length "mod181")
