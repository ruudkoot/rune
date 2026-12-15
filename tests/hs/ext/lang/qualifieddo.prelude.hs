-- QualifiedDo: `P.do` takes `>>=` and `>>` of the module `P` names, here
-- the Prelude, and nothing else: the `return` of its last statement is
-- Main's own (GHC's testsuite's qdorun004, its `mdo` left out). GHC 9.4.7
-- prints the same.
module Main (main) where

import Prelude (IO, print, ($))
import qualified Prelude as P

return :: a -> [a]
return x = [x, x]

main :: IO ()
main = do
  print $ P.do
    x <- [1, 2]
    return x
  print $ P.do { _ <- [1, 2 :: P.Int]; [] P.++ "ok" }
