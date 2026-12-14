-- DuplicateRecordFields across modules, after MicroHs's tests/RecordExport
-- (the extension corpus, tests/hs2010/corpus/extcorpus.tsv): Defs has
-- three types' `tag` and two types' `other`, and exports some of each;
-- Again exports them again, by a type's list, by `..` and by `module C`,
-- two types' `tag` among its exports. Each selector, called through a
-- qualified import, is its own type's. GHC 9.4.7 prints the same.
module Main (main) where

import qualified Defs as D1 (Cat (..))
import qualified Defs as D2 (Dog (Dog, other))
import qualified Defs as D3 (Crate (..))
import qualified Again as A1 (Cat (Cat, tag))
import qualified Again as A2 (Dog (..))
import qualified Again as A3 (Crate (..))

main :: IO ()
main = do
  putStrLn (D1.tag (D1.Cat "cat"))
  putStrLn (D2.other (D2.Dog "dog"))
  print (D3.tag (D3.Crate True))
  putStrLn (A1.tag (A1.Cat "cat again"))
  putStrLn (A2.other (A2.Dog "dog again"))
  print (A3.tag (A3.Crate False))
